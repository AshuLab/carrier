import { createHash, randomBytes } from 'node:crypto';
import { createServer, type IncomingMessage, type ServerResponse } from 'node:http';
import type { AddressInfo } from 'node:net';
import { createScopedLogger } from '@ashulab/universal-logger';
import { z } from 'zod';
import { version } from '../protocol/version.ts';
import type { Clock } from '../orchestration/clock.ts';
import type { AllowedHost } from './allowed-hosts.ts';
import type { Created } from './elsewhere.ts';
import type { OtherHosts } from './other-hosts.ts';
import { ChatRefused } from './runner.ts';

const log = createScopedLogger('sessions');

/** What a tool declares: it reads, it reads as the calling session, or it acts as the calling session. */
export const accessLevels = ['reads', 'readsAsSession', 'actsAsSession'] as const;
export type McpAccessLevel = (typeof accessLevels)[number];
export type McpCapability = 'read' | 'act';

const IDLE_MS = 24 * 60 * 60_000;
// 1 MiB: a tool call is small, and nothing here needs more.
const MAX_BODY_BYTES = 1024 * 1024;

// ---- tokens ----

type McpToken = { sessionId: string; invocationId: string; capabilities: ReadonlySet<McpCapability>; lastAliveAt: number };

const hashOf = (rawToken: string) => createHash('sha256').update(rawToken).digest('hex');

/** The credentials of the live conversations. Only the SHA-256 of a token is kept, in memory; the raw one is returned once, by `issue`. */
export class McpSessionRegistry {
  private readonly records = new Map<string, McpToken>();
  private readonly clock: Clock;

  constructor(clock: Clock) {
    this.clock = clock;
  }

  issue(args: { sessionId: string; invocationId: string; capabilities?: McpCapability[] }): string {
    const rawToken = randomBytes(32).toString('base64url');
    const now = this.clock.now();
    this.records.set(hashOf(rawToken), { sessionId: args.sessionId, invocationId: args.invocationId, capabilities: new Set(args.capabilities ?? ['read']), lastAliveAt: now });
    return rawToken;
  }

  /** The record of a live token, which counts as activity; a token idle for over 24 hours is gone. */
  lookup(rawToken: string): McpToken | undefined {
    const key = hashOf(rawToken);
    const record = this.records.get(key);
    if (record === undefined) return undefined;
    const now = this.clock.now();
    if (now - record.lastAliveAt > IDLE_MS) {
      this.records.delete(key);
      return undefined;
    }
    record.lastAliveAt = now;
    return record;
  }

  revokeByInvocation(invocationId: string): void {
    for (const [key, record] of this.records) if (record.invocationId === invocationId) this.records.delete(key);
  }

  revokeAll(): void {
    this.records.clear();
  }
}

// ---- tools ----

export type McpInvocationContext = { sessionId: string; invocationId: string; sessions: McpSessions };

export type McpTool<Input extends z.ZodType = z.ZodType> = {
  name: string;
  description: string;
  access: McpAccessLevel;
  input: Input;
  /** Set on a tool of the delegation: it is listed and callable only while the session may delegate. */
  delegation?: true;
  handler: (args: z.infer<Input>, ctx: McpInvocationContext) => Promise<unknown> | unknown;
};

/** The only way a tool exists: one without a valid access level does not. The host owns the list it serves, and the server refuses one that names a tool twice. */
export function defineTool<Input extends z.ZodType>(tool: McpTool<Input>): McpTool<Input> {
  if (!accessLevels.includes(tool.access)) throw new Error(`Tool ${tool.name} declares no valid access level`);
  return tool;
}

// ---- server ----

/** What the dispatcher asks the host about a session. */
export type McpSessions = {
  /** Whether the session still has its row. */
  exists(sessionId: string): boolean;
  /** Whether the session has a live conversation in the host. */
  live(sessionId: string): boolean;
  /** The name of the host this runs on. */
  host: string;
  /** The other hosts a tool's `host` can name. */
  hosts: OtherHosts;
  /** What the session is, from its row and its live options: nothing that says where a binary or a login is on this machine. */
  snapshot(sessionId: string): { id: string; agent: string; harness: string; folder: string; model: string | null; options: Record<string, string> };
  /** Why the session may not delegate now, in words, or undefined when it may: its current options, the harness and whether it is a child. */
  delegationRefusal(sessionId: string): string | undefined;
  /** Keeps the page an agent shows and says it in its conversation; refuses with words one that cannot be shown. */
  showPage(sessionId: string, title: string, source: { html: string } | { path: string }): Promise<void>;
  /** The configured chat agents. */
  agents(): { name: string; harness: string; account: string; model?: string; found: boolean }[];
  /** The options the agent is configured with (its model apart), by the harness's own ids; refuses an agent that is not configured. */
  agentOptions(name: string): Record<string, string>;
  /** The options the agent's harness lists, with their values: it starts the agent briefly, never with the MCP (kept ten minutes); rejects when it cannot. */
  offer(name: string): Promise<{ id: string; values: { id: string; label: string }[] }[]>;
  /** The stored events of a session of the given kinds with a position above `after`, oldest first, at most `limit`: the kind filters before the limit; `since` (inclusive) and `until` (exclusive) keep the events stored in that interval, in ms since the epoch. A position is the event's id. With `before` (a position, or `end`) it is instead the newest `limit` events below it, still oldest first, and `after` is ignored. */
  storedEvents(sessionId: string, args: { after: number; before?: number | 'end'; since?: number; until?: number; kinds: string[]; limit: number }): StoredEvent[];
  /** One stored event of that session and of one of those kinds, or none; an event of another session is none. */
  storedEvent(sessionId: string, position: number, kinds: string[]): StoredEvent | undefined;
  /** How the tool calls of that session with those ids ended, by call id; a call still running or unknown is absent. */
  toolStatuses(sessionId: string, callIds: string[]): Record<string, 'ok' | 'err'>;
  /** Starts a child session of `parentId` for a configured agent with the task as its first message, and answers its id once its conversation is open and the task sent; refuses with words ([ADR 0033](../../docs/adr/sessions/0033-an-agent-delegates-to-another-agent-through-child-sessions-and-every-delegation-asks-the-person.md)). A `requestId` seen before returns the child it made. */
  startChild(parentId: string, args: { agent: string; task: string; model?: string; effort?: string; requestId?: string }): Promise<{ childId: string }>;
  /** The person's other sessions, and whether this one reaches each; refused to a child. */
  listSessions(sessionId: string): { id: string; title: string; repository: string; agent: string; state: string; reachable: boolean }[];
  /** Creates a user session for the caller (ADR 0090), in `projectFolder` (a registered project's folder, or a function that resolves it and that the session calls after a seen `requestId` is answered and the person's turn is checked) or else the caller's own folder; refuses with words. */
  createSession(sessionId: string, args: { task: string; agent?: string; model?: string; effort?: string; projectFolder?: string | (() => string); requestId?: string; wake?: boolean }): Promise<{ sessionId: string }>;
  /** Creates the session on an allowed host, in its `project`; `account` left out is the one of the caller's name there. It answers nothing back yet; refuses with words. */
  createSessionOn(host: AllowedHost, sessionId: string, args: { task: string; account?: string; model?: string; effort?: string; project?: string; requestId?: string; wake?: boolean }): Promise<Created>;
  /** Sends a message to a session the caller reaches; refuses with words. */
  sendToSession(sessionId: string, targetId: string, args: { message: string; requestId?: string }): Promise<{ sent: true }>;
  /** Stops what a session the caller reaches is doing. */
  stopSession(sessionId: string, targetId: string): Promise<{ stopped: boolean }>;
  /** Waits until none of the sessions the caller reaches is working or being prepared, or `timeoutMs` passes, and answers how each stands; refuses an id it does not reach like one that does not exist. */
  waitSessions(sessionId: string, targetIds: string[], timeoutMs: number): Promise<SessionReport[]>;
  /** Whether `sessionId` may read `otherId`: its child, its parent, or a session it reaches (ADR 0089). */
  related(sessionId: string, otherId: string): boolean;
  /** Waits until none of the children of `parentId` is working (one that waits for an approval counts as stopped) or `timeoutMs` passes, and answers the state of each, with the last assistant message of one that is done; refuses with words an id that is not a child of `parentId`. */
  waitChildren(parentId: string, childIds: string[], timeoutMs: number): Promise<ChildReport[]>;
  /** The children of `parentId`, oldest first, with their state. */
  listChildren(parentId: string): Pick<ChildReport, 'childId' | 'agent' | 'state'>[];
  /** Cuts off a child of `parentId` and answers how it stands; refuses an id that is not its child. */
  cancelChild(parentId: string, childId: string): Promise<ChildReport>;
};

export type ChildState = 'working' | 'needs_approval' | 'done' | 'error' | 'usage_limit' | 'interrupted';
/** What a child waits for the person to approve: the tool and, as the host stored it (redacted), the command or argument, or the first question it asks, each cut with an ellipsis. */
export type ChildApproval = { tool: string; arg?: string; question?: string };
/** `waitingFor` lists the first approvals of a child that needs one, and `more` counts the ones it leaves out. */
export type ChildReport = { childId: string; agent: string; state: ChildState; message?: string; waitingFor?: ChildApproval[]; more?: number };

/** How a session another one reaches stands, as `session_wait` answers it. */
export type SessionReport = { id: string; state: 'working' | 'done' | 'needs_approval' | 'error' | 'interrupted'; message?: string };

export type StoredEvent = { position: number; kind: string; data: Record<string, unknown> };

export type McpServer = { url: string; close(): Promise<void> };

const SERVER_NAME = 'carrier-sessions';
const protocolVersions = ['2025-06-18', '2025-03-26', '2024-11-05'];
const serverInfo = { name: SERVER_NAME, version };
const capabilities = { tools: {} };

const rpcRequest = z.object({ jsonrpc: z.literal('2.0'), method: z.string(), id: z.union([z.string(), z.number()]).optional(), params: z.record(z.string(), z.unknown()).optional() });
const callParams = z.object({ name: z.string(), arguments: z.unknown().optional() });

const rpcError = (id: string | number | null, code: number, message: string) => ({ jsonrpc: '2.0', id, error: { code, message } });
const toolResult = (text: string, isError: boolean) => ({ content: [{ type: 'text', text }], isError });

/** Loopback HTTP MCP server on `127.0.0.1`, an ephemeral port, `/mcp`. Every request needs the bearer token of a live conversation. */
export async function startMcpServer(deps: { registry: McpSessionRegistry; sessions: McpSessions; tools: McpTool[] }): Promise<McpServer> {
  for (const tool of deps.tools) defineTool(tool); // a tool built as a literal, without `defineTool`, is held to the same rule
  const tools = new Map(deps.tools.map((tool) => [tool.name, tool]));
  if (tools.size !== deps.tools.length) throw new Error('A tool is listed twice');

  const send = (res: ServerResponse, status: number, body?: unknown, headers: Record<string, string> = {}) => {
    res.writeHead(status, body === undefined ? headers : { 'content-type': 'application/json', ...headers });
    res.end(body === undefined ? undefined : JSON.stringify(body));
  };

  const readBody = (req: IncomingMessage, res: ServerResponse): Promise<string | undefined> =>
    new Promise((resolve) => {
      const chunks: Buffer[] = [];
      let size = 0;
      const tooBig = () => {
        send(res, 413, undefined, { connection: 'close' });
        req.resume(); // the rest is thrown away; the connection closes after the reply
        resolve(undefined);
      };
      if (Number(req.headers['content-length']) > MAX_BODY_BYTES) return tooBig();
      req.on('data', (chunk: Buffer) => {
        size += chunk.length;
        if (size > MAX_BODY_BYTES) {
          chunks.length = 0;
          if (!res.headersSent) tooBig();
          return;
        }
        chunks.push(chunk);
      });
      req.on('end', () => {
        if (!res.headersSent) resolve(Buffer.concat(chunks).toString('utf8'));
      });
      req.on('error', () => resolve(undefined));
    });

  /** What a token's session is let to use: a tool that reads as the session needs `read`, one that acts as it needs `act`, and one that just reads needs nothing. */
  const allowed = (token: McpToken, tool: McpTool) => tool.access === 'reads' || token.capabilities.has(tool.access === 'actsAsSession' ? 'act' : 'read');

  const callTool = async (token: McpToken, params: unknown) => {
    const call = callParams.safeParse(params);
    if (!call.success) return { error: { code: -32602, message: 'Invalid params' } };
    const tool = tools.get(call.data.name);
    if (tool === undefined) return { error: { code: -32602, message: `Unknown tool ${call.data.name}` } };

    if (!allowed(token, tool)) return { result: toolResult('This session may not use this tool', true) };
    if (tool.access === 'readsAsSession' && !deps.sessions.exists(token.sessionId)) return { result: toolResult('This session no longer exists', true) };
    if (tool.access === 'actsAsSession' && !deps.sessions.live(token.sessionId)) return { result: toolResult('This session is not live', true) };
    // the mode can change after the agent listed its tools, so this check, and not the listing, is the one that holds
    const refusal = tool.delegation === true ? deps.sessions.delegationRefusal(token.sessionId) : undefined;
    if (refusal !== undefined) return { result: toolResult(refusal, true) };

    // an omitted `arguments` is `{}`; null, arrays, primitives and (for a strict schema) unknown keys are for the schema to refuse
    const args = tool.input.safeParse(call.data.arguments === undefined ? {} : call.data.arguments);
    if (!args.success) return { result: toolResult(`Invalid arguments: ${z.prettifyError(args.error)}`, true) };
    try {
      const out = await tool.handler(args.data, { sessionId: token.sessionId, invocationId: token.invocationId, sessions: deps.sessions });
      return { result: toolResult(JSON.stringify(out ?? null), false) };
    } catch (error) {
      if (error instanceof ChatRefused) return { result: toolResult(error.message, true) };
      log.error(`mcp tool ${tool.name} failed`, error);
      return { result: toolResult('The tool failed', true) };
    }
  };

  const handle = async (req: IncomingMessage, res: ServerResponse) => {
    if (new URL(req.url ?? '/', 'http://127.0.0.1').pathname !== '/mcp') return send(res, 404);
    if (req.method !== 'POST') return send(res, 405, undefined, { allow: 'POST' });

    const bearer = /^Bearer ([A-Za-z0-9_-]{43})$/.exec(req.headers.authorization ?? '');
    const token = bearer?.[1] === undefined ? undefined : deps.registry.lookup(bearer[1]);
    if (token === undefined) return send(res, 401, undefined, { 'www-authenticate': 'Bearer' });

    const text = await readBody(req, res);
    if (text === undefined) return;
    let json: unknown;
    try {
      json = JSON.parse(text);
    } catch {
      return send(res, 200, rpcError(null, -32700, 'Parse error'));
    }
    const rpc = rpcRequest.safeParse(json);
    if (!rpc.success) return send(res, 200, rpcError(null, -32600, 'Invalid request'));
    const { id, method, params } = rpc.data;
    if (id === undefined) return send(res, 202); // a notification, `notifications/initialized` or any other, wants no answer

    const reply = (result: unknown) => send(res, 200, { jsonrpc: '2.0', id, result });
    const fail = (code: number, message: string) => send(res, 200, rpcError(id, code, message));
    switch (method) {
      case 'initialize': {
        const asked = params?.protocolVersion;
        return reply({ protocolVersion: typeof asked === 'string' && protocolVersions.includes(asked) ? asked : protocolVersions[0], capabilities, serverInfo });
      }
      case 'server/discover':
        return reply({ supportedVersions: protocolVersions, capabilities, serverInfo });
      case 'ping':
        return reply({});
      case 'tools/list':
        return reply({ tools: [...tools.values()].filter((t) => allowed(token, t) && (t.delegation !== true || deps.sessions.delegationRefusal(token.sessionId) === undefined)).map((t) => ({ name: t.name, description: t.description, inputSchema: z.toJSONSchema(t.input) })) });
      case 'tools/call': {
        const called = await callTool(token, params);
        return called.error === undefined ? reply(called.result) : fail(called.error.code, called.error.message);
      }
      default:
        return fail(-32601, 'Method not found');
    }
  };

  const server = createServer((req, res) => {
    handle(req, res).catch((error: unknown) => {
      log.error('mcp request failed', error);
      if (res.headersSent) res.destroy();
      else send(res, 500);
    });
  });
  await new Promise<void>((resolve, reject) => {
    server.once('error', reject);
    server.listen(0, '127.0.0.1', resolve);
  });
  const { port } = server.address() as AddressInfo;
  return {
    url: `http://127.0.0.1:${port}/mcp`,
    close: () =>
      new Promise((resolve) => {
        server.close(() => resolve());
        server.closeAllConnections();
      }),
  };
}
