import { createHash } from 'node:crypto';
import { mkdirSync, mkdtempSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { connect } from 'node:net';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { z } from 'zod';
import { FakeClock } from '../orchestration/fake.ts';
import { capabilities } from './mcp/capabilities.ts';
import { accountList } from './mcp/accounts.ts';
import { providerRunList, providerRunStart, providerRunStop, providerRunWait } from './mcp/provider-run.ts';
import { projectList } from './mcp/projects.ts';
import { sessionCreate, sessionList, sessionWait } from './mcp/sessions.ts';
import { mcpTools } from './mcp/tools.ts';
import { sessionRead } from './mcp/read.ts';
import { delegationRefusal } from './levels.ts';
import { hostList } from './mcp/host.ts';
import { chatAgentsOf } from './account.ts';
import { openSessionsDatabase } from './db.ts';
import { createElsewhere } from './elsewhere.ts';
import { FakeChatRunner, FakeGit, FakeRemoteHost, fakeProjects } from './fake.ts';
import { createSessions } from './sessions.ts';
import { createOtherHosts } from './other-hosts.ts';
import { sessionsPlacesOf } from '../config/places.ts';
import { type AllowedHost, createAllowedHosts } from './allowed-hosts.ts';
import { RequestRefused, type ConnectHost } from './remote-host.ts';
import { defineTool, McpSessionRegistry, startMcpServer, type McpServer, type McpSessions, type StoredEvent } from './mcp.ts';
import { ChatRefused } from './runner.ts';

const DAY = 24 * 60 * 60_000;
/** A server with no allowed host, called `box`. */
const noHosts = createOtherHosts({ clock: new FakeClock(), name: 'box' });

let clock: FakeClock;
let registry: McpSessionRegistry;
let server: McpServer;
let existing: Set<string>;
let liveOnes: Set<string>;
let seen: { args: unknown; ctx: unknown }[];
let started: { parentId: string; args: unknown }[];

const echo = defineTool({
  name: 'test_echo',
  description: 'Reads, for any token',
  access: 'reads',
  input: z.strictObject({ text: z.string() }),
  handler: (args, ctx) => {
    seen.push({ args, ctx });
    return { said: args.text };
  },
});
const whoami = defineTool({
  name: 'test_whoami',
  description: 'Reads as the session',
  access: 'readsAsSession',
  input: z.strictObject({}),
  handler: (args, ctx) => {
    seen.push({ args, ctx });
    return { session: ctx.sessionId };
  },
});
const change = defineTool({
  name: 'test_change',
  description: 'Acts as the session',
  access: 'actsAsSession',
  input: z.strictObject({}),
  handler: () => 'changed',
});
const refuses = defineTool({
  name: 'test_refuses',
  description: 'Says why not',
  access: 'reads',
  input: z.strictObject({}),
  handler: () => {
    throw new ChatRefused('test.refused', 'Not today');
  },
});
const breaks = defineTool({
  name: 'test_breaks',
  description: 'Fails with a detail that is not for the agent',
  access: 'reads',
  input: z.strictObject({}),
  handler: () => {
    throw new Error('disk said secret things');
  },
});
const tools = [echo, whoami, change, refuses, breaks];

beforeEach(async () => {
  clock = new FakeClock();
  registry = new McpSessionRegistry(clock);
  existing = new Set(['s1']);
  liveOnes = new Set(['s1']);
  seen = [];
  started = [];
  server = await startMcpServer({ registry, tools, sessions: { host: 'box', hosts: noHosts, exists: (id) => existing.has(id), showPage: async () => {}, live: (id) => liveOnes.has(id), snapshot: () => { throw new Error('not used'); }, agents: () => [], agentOptions: () => ({}), offer: async () => [], storedEvents: () => [], storedEvent: () => undefined, toolStatuses: () => ({}), delegationRefusal: () => undefined, startChild: async (parentId, args) => (started.push({ parentId, args }), { childId: 'child-1' }), related: () => false, waitChildren: async () => [], listChildren: () => [], cancelChild: async () => { throw new Error('not used'); }, listSessions: () => [], createSession: async () => { throw new Error('not used'); }, createSessionOn: async () => { throw new Error('not used'); }, sendToSession: async () => { throw new Error('not used'); }, stopSession: async () => { throw new Error('not used'); }, waitSessions: async () => [] } });
});
afterEach(() => server.close());

const post = (token: string | undefined, body: unknown, headers: Record<string, string> = {}) =>
  fetch(server.url, { method: 'POST', headers: { 'content-type': 'application/json', ...(token !== undefined && { authorization: `Bearer ${token}` }), ...headers }, body: typeof body === 'string' ? body : JSON.stringify(body) });
const rpc = async (token: string, method: string, params?: unknown) => {
  const res = await post(token, { jsonrpc: '2.0', id: 1, method, ...(params !== undefined && { params }) });
  expect(res.status).toBe(200);
  return (await res.json()) as { id: unknown; result?: any; error?: { code: number; message: string } };
};
const call = (token: string, name: string, args?: unknown) => rpc(token, 'tools/call', { name, ...(args !== undefined && { arguments: args }) });
const issue = (capabilities?: ('read' | 'act')[], sessionId = 's1', invocationId = 'i1') => registry.issue({ sessionId, invocationId, ...(capabilities && { capabilities }) });

test('the registry issues 32 random bytes as base64url and keeps only their hash', () => {
  const a = issue();
  const b = issue();
  expect(a).toMatch(/^[A-Za-z0-9_-]{43}$/);
  expect(a).not.toBe(b);
  const keys = [...(registry as any).records.keys()];
  expect(keys).toContain(createHash('sha256').update(a).digest('hex'));
  expect(JSON.stringify([...(registry as any).records.values()])).not.toContain(a);
  expect(registry.lookup(a)).toMatchObject({ sessionId: 's1', invocationId: 'i1', capabilities: new Set(['read']) });
});

test('a token expires after 24 hours without activity and a valid lookup refreshes it', () => {
  const token = issue();
  clock.time = DAY;
  expect(registry.lookup(token)?.lastAliveAt).toBe(DAY); // exactly 24 hours is still alive
  clock.time = 2 * DAY;
  expect(registry.lookup(token)).toBeDefined(); // refreshed a day ago
  clock.time = 3 * DAY + 1;
  expect(registry.lookup(token)).toBeUndefined();
  clock.time = 3 * DAY + 2;
  expect(registry.lookup(token)).toBeUndefined(); // and it stays gone
});

test('revoking by invocation takes only that conversation', () => {
  const a = issue(undefined, 's1', 'i1');
  const b = issue(undefined, 's1', 'i2');
  registry.revokeByInvocation('i1');
  expect(registry.lookup(a)).toBeUndefined();
  expect(registry.lookup(b)).toBeDefined();
  registry.revokeAll();
  expect(registry.lookup(b)).toBeUndefined();
});

test('401 when the bearer token is missing, malformed, unknown, revoked or expired', async () => {
  const token = issue();
  const ping = { jsonrpc: '2.0', id: 1, method: 'ping' };
  for (const authorization of [undefined, 'Basic abc', 'Bearer', 'Bearer short', `Bearer ${'A'.repeat(43)}`, token, `bearer ${token}`]) {
    const res = await fetch(server.url, { method: 'POST', headers: { ...(authorization && { authorization }) }, body: JSON.stringify(ping) });
    expect(res.status, String(authorization)).toBe(401);
  }
  expect((await post(token, ping)).status).toBe(200);
  registry.revokeByInvocation('i1');
  expect((await post(token, ping)).status).toBe(401);
  const idle = issue();
  clock.time = DAY + 1;
  expect((await post(idle, ping)).status).toBe(401);
});

test('405 for anything but POST, 404 for another path', async () => {
  const token = issue();
  for (const method of ['GET', 'PUT', 'DELETE']) {
    const res = await fetch(server.url, { method, headers: { authorization: `Bearer ${token}` } });
    expect(res.status).toBe(405);
    expect(res.headers.get('allow')).toBe('POST');
  }
  expect((await fetch(server.url.replace('/mcp', '/other'), { method: 'POST' })).status).toBe(404);
});

// The status of a POST sent over a raw socket: a refusal that closes the connection while the body is still being written must not turn into a rejection of the test.
const statusOf = (token: string, headers: Record<string, string>, body?: string) =>
  new Promise<number>((resolve, reject) => {
    const url = new URL(server.url);
    const socket = connect(Number(url.port), url.hostname);
    let received = '';
    const answer = () => {
      const status = /^HTTP\/1\.1 (\d{3})/.exec(received)?.[1];
      if (status !== undefined) resolve(Number(status));
      else reject(new Error('no answer'));
    };
    socket.on('data', (chunk) => (received += chunk.toString('latin1')));
    socket.on('error', () => {}); // a reset after the answer is expected
    socket.on('close', answer);
    const head = Object.entries({ host: url.host, authorization: `Bearer ${token}`, 'content-type': 'application/json', ...headers }).map(([name, value]) => `${name}: ${value}`).join('\r\n');
    socket.write(`POST ${url.pathname} HTTP/1.1\r\n${head}\r\nconnection: close\r\n\r\n`);
    if (body !== undefined) socket.write(`${body.length.toString(16)}\r\n${body}\r\n0\r\n\r\n`);
  });

test('413 for a body over 1 MiB, and one right at the limit gets through', async () => {
  const token = issue();
  const padded = (bytes: number) => JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'ping', params: { pad: '' } }).replace('""', `"${'x'.repeat(bytes - 60)}"`);
  const huge = padded(1024 * 1024 + 1);
  expect(Buffer.byteLength(huge)).toBe(1024 * 1024 + 1);
  // the declared length alone is refused, before any of the body is sent: no connection is reset under the client
  expect(await statusOf(token, { 'content-length': String(1024 * 1024 + 1) })).toBe(413);
  // chunked, with no content-length to read first: the server answers as soon as the limit is crossed and closes, so the client may see the connection reset after the answer
  expect(await statusOf(token, { 'transfer-encoding': 'chunked' }, huge)).toBe(413);
  const fits = padded(1024 * 1024);
  expect(Buffer.byteLength(fits)).toBe(1024 * 1024);
  expect((await post(token, fits)).status).toBe(200);
});

test('malformed JSON is -32700 and a body that is not JSON-RPC is -32600', async () => {
  const token = issue();
  const bad = await post(token, '{"jsonrpc":');
  expect(bad.status).toBe(200);
  expect(await bad.json()).toEqual({ jsonrpc: '2.0', id: null, error: { code: -32700, message: 'Parse error' } });
  for (const body of [[], 'null', { jsonrpc: '1.0', id: 1, method: 'x' }, [{ jsonrpc: '2.0', id: 1, method: 'ping' }]]) {
    const res = await post(token, body);
    expect(((await res.json()) as any).error.code).toBe(-32600);
  }
});

test('initialize, server/discover, ping and unknown methods', async () => {
  const token = issue();
  const init = await rpc(token, 'initialize', { protocolVersion: '2025-03-26', capabilities: {}, clientInfo: { name: 'x', version: '1' } });
  expect(init.result).toMatchObject({ protocolVersion: '2025-03-26', capabilities: { tools: {} }, serverInfo: { name: 'carrier-sessions' } });
  expect((await rpc(token, 'initialize', { protocolVersion: '1999-01-01' })).result.protocolVersion).toBe('2025-06-18');
  // of a version this server does not speak: a client that hears it is unknown goes on with `initialize`
  expect((await rpc(token, 'server/discover')).error?.code).toBe(-32601);
  expect((await rpc(token, 'ping')).result).toEqual({});
  expect((await rpc(token, 'resources/list')).error?.code).toBe(-32601);
});

test('notifications get 202 and no body, known or not', async () => {
  const token = issue();
  for (const method of ['notifications/initialized', 'notifications/whatever']) {
    const res = await post(token, { jsonrpc: '2.0', method });
    expect(res.status).toBe(202);
    expect(await res.text()).toBe('');
  }
});

test('tools/list names the tools the token may use with their JSON schema, and leaves out the ones that act unless it has act', async () => {
  const token = issue();
  const { result } = await rpc(token, 'tools/list');
  expect(result.tools.map((t: any) => t.name)).toEqual(tools.filter((t) => t.access !== 'actsAsSession').map((t) => t.name));
  expect((await rpc(issue(['read', 'act']), 'tools/list')).result.tools.map((t: any) => t.name)).toEqual(tools.map((t) => t.name));
  expect(result.tools[0]).toMatchObject({ name: 'test_echo', description: 'Reads, for any token', inputSchema: { type: 'object', properties: { text: { type: 'string' } }, additionalProperties: false } });
});

test('tools/call runs the handler with the session of the token and answers its JSON', async () => {
  const token = issue();
  const { result } = await call(token, 'test_echo', { text: 'hi' });
  expect(result).toEqual({ content: [{ type: 'text', text: '{"said":"hi"}' }], isError: false });
  expect(seen[0]).toEqual({ args: { text: 'hi' }, ctx: { sessionId: 's1', invocationId: 'i1', sessions: expect.any(Object) } });
  expect((await rpc(token, 'tools/call', { name: 'nope' })).error?.code).toBe(-32602);
  expect((await rpc(token, 'tools/call', { arguments: {} })).error?.code).toBe(-32602);
});

test('a handler that throws: a ChatRefused says why, anything else is "The tool failed"', async () => {
  const token = issue();
  expect((await call(token, 'test_refuses', {})).result).toEqual({ content: [{ type: 'text', text: 'Not today' }], isError: true });
  expect((await call(token, 'test_breaks', {})).result).toEqual({ content: [{ type: 'text', text: 'The tool failed' }], isError: true });
});

test('reads needs a valid token and nothing else', async () => {
  const token = issue([]); // no capability at all
  existing.clear();
  expect((await call(token, 'test_echo', { text: 'x' })).result.isError).toBe(false);
});

test('readsAsSession needs the read capability and a session that still exists', async () => {
  expect((await call(issue([]), 'test_whoami', {})).result).toMatchObject({ isError: true, content: [{ text: 'This session may not use this tool' }] });
  const token = issue(['read']);
  expect((await call(token, 'test_whoami', {})).result.isError).toBe(false);
  liveOnes.clear(); // not live, but the row is there: still fine
  expect((await call(token, 'test_whoami', {})).result.isError).toBe(false);
  existing.clear();
  expect((await call(token, 'test_whoami', {})).result).toMatchObject({ isError: true, content: [{ text: 'This session no longer exists' }] });
});

test('actsAsSession needs the act capability and a live session', async () => {
  expect((await call(issue(['read']), 'test_change', {})).result).toMatchObject({ isError: true, content: [{ text: 'This session may not use this tool' }] });
  const token = issue(['read', 'act']);
  expect((await call(token, 'test_change', {})).result).toMatchObject({ isError: false, content: [{ text: '"changed"' }] });
  liveOnes.clear();
  expect((await call(token, 'test_change', {})).result).toMatchObject({ isError: true, content: [{ text: 'This session is not live' }] });
});

test('a tool that declares no valid access level cannot be defined, and a server refuses a tool listed twice', async () => {
  const spec = { description: 'x', input: z.strictObject({}), handler: () => 1 };
  expect(() => defineTool({ name: 'test_no_access', ...spec } as any)).toThrow('no valid access level');
  expect(() => defineTool({ name: 'test_bad_access', access: 'writes', ...spec } as any)).toThrow('no valid access level');
  await expect(startMcpServer({ registry, sessions: {} as any, tools: [echo, echo] })).rejects.toThrow('listed twice');
  await expect(startMcpServer({ registry, sessions: {} as any, tools: [{ name: 'test_literal', access: 'writes', ...spec } as any] })).rejects.toThrow('no valid access level');
});

test('capabilities is a readsAsSession tool that takes no arguments and answers what the session lends it', async () => {
  expect(capabilities).toMatchObject({ name: 'capabilities', access: 'readsAsSession' });
  const view = { id: 's1', agent: 'a', harness: 'claude', folder: '/work', model: null, options: {} };
  const own = await startMcpServer({
    registry,
    tools: [capabilities],
    sessions: { host: 'box', hosts: noHosts, exists: () => true, showPage: async () => {}, live: () => true, snapshot: (id) => ({ ...view, id }), agents: () => [{ name: 'a', harness: 'claude', account: 'claude', found: true }], agentOptions: () => ({}), offer: async () => [], storedEvents: () => [], storedEvent: () => undefined, toolStatuses: () => ({}), delegationRefusal: () => undefined, startChild: async () => { throw new Error('not used'); }, related: () => false, waitChildren: async () => [], listChildren: () => [], cancelChild: async () => { throw new Error('not used'); }, listSessions: () => [], createSession: async () => { throw new Error('not used'); }, createSessionOn: async () => { throw new Error('not used'); }, sendToSession: async () => { throw new Error('not used'); }, stopSession: async () => { throw new Error('not used'); }, waitSessions: async () => [] },
  });
  try {
    const token = issue();
    const ask = async (args?: unknown) => ((await (await fetch(own.url, { method: 'POST', headers: { authorization: `Bearer ${token}` }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'capabilities', ...(args !== undefined && { arguments: args }) } }) })).json()) as any).result;
    for (const args of [undefined, {}]) {
      const result = await ask(args);
      expect(result.isError).toBe(false);
      expect(JSON.parse(result.content[0].text)).toEqual({ session: view, host: 'box' });
    }
    expect((await ask({ extra: 1 })).isError).toBe(true);
    expect((await ask([])).isError).toBe(true);
  } finally {
    await own.close();
  }
});

// ---- session_read ----

type Stored = StoredEvent & { sessionId: string; at?: number };
const longText = 'x'.repeat(9000);
const stored: Stored[] = [
  { sessionId: 's1', position: 1, kind: 'user', at: Date.parse('2026-12-14T09:00:00Z'), data: { text: 'hello' } },
  { sessionId: 's1', position: 2, kind: 'reasoning', data: { text: 'private thoughts' } },
  { sessionId: 's1', position: 3, kind: 'tool_start', data: { callId: 'c1', tool: 'Bash', arg: 'ls' } },
  { sessionId: 's1', position: 4, kind: 'tool_end', data: { callId: 'c1', tool: 'Bash', output: ['TOP SECRET OUTPUT'], status: 'ok' } },
  { sessionId: 's1', position: 5, kind: 'tool_start', data: { callId: 'c2', tool: 'Read' } },
  { sessionId: 's1', position: 6, kind: 'tool_start', data: { callId: 'c3', tool: 'Grep', arg: 'foo' } },
  { sessionId: 's1', position: 7, kind: 'tool_end', data: { callId: 'c3', tool: 'Grep', output: ['STDERR'], status: 'err' } },
  { sessionId: 's1', position: 8, kind: 'assistant', at: Date.parse('2026-12-14T10:00:00Z'), data: { text: longText } },
  { sessionId: 's1', position: 9, kind: 'user', at: Date.parse('2026-12-14T11:00:00Z'), data: { text: '/review src', command: 'review' } },
  { sessionId: 's2', position: 10, kind: 'assistant', data: { text: 'not yours' } },
];
const store: McpSessions = {
  host: 'box',
  hosts: noHosts,
  exists: (id) => id === 's1' || id === 's2',
  live: () => true,
  snapshot: () => { throw new Error('not used'); },
  agents: () => [],
  agentOptions: () => ({}),
  offer: async () => [],
  storedEvents: (id, { after, before, since, until, kinds, limit }) => {
    const of = stored.filter((e) => e.sessionId === id && kinds.includes(e.kind) && (since === undefined || (e.at ?? 0) >= since) && (until === undefined || (e.at ?? 0) < until));
    return before === undefined ? of.filter((e) => e.position > after).slice(0, limit) : of.filter((e) => before === 'end' || e.position < before).slice(-limit);
  },
  storedEvent: (id, position, kinds) => stored.find((e) => e.sessionId === id && e.position === position && kinds.includes(e.kind)),
  delegationRefusal: () => undefined,
  startChild: async () => { throw new Error('not used'); },
  related: () => false,
  showPage: async () => {},
  waitChildren: async () => [],
  listChildren: () => [],
  cancelChild: async () => { throw new Error('not used'); }, listSessions: () => [], createSession: async () => { throw new Error('not used'); }, createSessionOn: async () => { throw new Error('not used'); }, sendToSession: async () => { throw new Error('not used'); }, stopSession: async () => { throw new Error('not used'); }, waitSessions: async () => [],
  toolStatuses: (_id, callIds) => Object.fromEntries(callIds.flatMap((c): [string, 'ok' | 'err'][] => (c === 'c1' ? [[c, 'ok']] : c === 'c3' ? [[c, 'err']] : []))),
};

test('session_read reads from the end, before a position and between two times, says whether there are earlier events, and refuses what an agent can act on', async () => {
  const own = await startMcpServer({ registry, tools: [sessionRead], sessions: store });
  try {
    const token = issue();
    const ask = async (args?: unknown) => {
      const res = (await (await fetch(own.url, { method: 'POST', headers: { authorization: `Bearer ${token}` }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'session_read', ...(args !== undefined && { arguments: args }) } }) })).json()) as any;
      return { isError: res.result.isError as boolean, body: res.result.isError ? (res.result.content[0].text as string) : JSON.parse(res.result.content[0].text) };
    };
    const positions = (read: { body: any }) => read.body.events.map((e: any) => e.position);

    const end = await ask({ fromEnd: true, limit: 2 });
    expect(positions(end)).toEqual([8, 9]); // the newest, oldest first
    expect(end.body).not.toHaveProperty('nextPosition');
    expect(end.body.earlierPosition).toBe(8);
    const earlier = await ask({ beforePosition: end.body.earlierPosition, limit: 2 });
    expect(positions(earlier)).toEqual([1]);
    expect(earlier.body.earlierPosition).toBeNull();
    expect(positions(await ask({ fromEnd: true, view: 'activity', limit: 3 }))).toEqual([6, 8, 9]);
    expect((await ask({ fromEnd: true })).body.earlierPosition).toBeNull(); // all three fit

    expect(positions(await ask({ since: '2026-12-14T10:00:00Z' }))).toEqual([8, 9]); // inclusive
    expect(positions(await ask({ since: '2026-12-14T10:00:00Z', until: '2026-12-14T11:00:00Z' }))).toEqual([8]); // exclusive
    expect(positions(await ask({ since: '2026-12-14T12:00:00+02:00', until: '2026-12-14T13:00:00+02:00' }))).toEqual([8]); // an offset is a time
    const from = await ask({ since: '2026-12-14T09:30:00Z', limit: 1 });
    expect(from.body).toMatchObject({ events: [{ position: 8 }], nextPosition: 8 }); // forward, as with afterPosition
    expect(positions(await ask({ since: '2026-12-14T09:00:00Z', fromEnd: true, limit: 5 }))).toEqual([1, 8, 9]);

    const both = await ask({ fromEnd: true, afterPosition: 1 });
    expect(both.isError).toBe(true);
    expect(both.body).toContain('pass only one');
    expect((await ask({ beforePosition: 5, afterPosition: 1 })).isError).toBe(true);
    const bad = await ask({ since: 'yesterday' });
    expect(bad.isError).toBe(true);
    expect(bad.body).toContain('ISO 8601');
    expect((await ask({ until: '2026-12-14' })).isError).toBe(true);
    expect(sessionRead.description).toContain('fromEnd');
  } finally {
    await own.close();
  }
});

test('session_read says a message another session sent is from an agent, with the sender, and never reads it as the person\'s', async () => {
  const from = { sessionId: 's9', title: 'The other one' };
  const sent: Stored[] = [
    { sessionId: 's1', position: 1, kind: 'user', data: { text: 'typed by the person' } },
    { sessionId: 's1', position: 2, kind: 'user', data: { text: 'sent by an agent', from } },
  ];
  const own = await startMcpServer({ registry, tools: [sessionRead], sessions: { ...store, storedEvents: (_id, { kinds }) => sent.filter((e) => kinds.includes(e.kind)), storedEvent: (_id, position) => sent.find((e) => e.position === position) } });
  try {
    const token = issue();
    const ask = async (args?: unknown) => {
      const res = (await (await fetch(own.url, { method: 'POST', headers: { authorization: `Bearer ${token}` }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'session_read', ...(args !== undefined && { arguments: args }) } }) })).json()) as any;
      return JSON.parse(res.result.content[0].text);
    };
    const { events } = await ask();
    expect(events[0]).toEqual({ position: 1, id: '1', kind: 'user', text: 'typed by the person' });
    expect(events[1]).toEqual({ position: 2, id: '2', kind: 'agent', from, text: 'sent by an agent' });
    expect(await ask({ itemId: '2' })).toEqual({ itemId: '2', kind: 'agent', from, text: 'sent by an agent', nextTextOffset: null });
    expect(await ask({ itemId: '1' })).toEqual({ itemId: '1', text: 'typed by the person', nextTextOffset: null });
  } finally {
    await own.close();
  }
});

test('session_read shows a wake as one, from the session that ended, with the answer', async () => {
  const wake: Stored = { sessionId: 's1', position: 2, kind: 'wake', data: { text: 'The session "Docs", created here, finished.', session: 's9', title: 'Docs', outcome: 'ok', answer: 'All written' } };
  const sent: Stored[] = [{ sessionId: 's1', position: 1, kind: 'user', data: { text: 'typed by the person' } }, wake];
  const own = await startMcpServer({ registry, tools: [sessionRead], sessions: { ...store, storedEvents: (_id, { kinds }) => sent.filter((e) => kinds.includes(e.kind)), storedEvent: (_id, position) => sent.find((e) => e.position === position) } });
  try {
    const token = issue();
    const res = (await (await fetch(own.url, { method: 'POST', headers: { authorization: `Bearer ${token}` }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'session_read' } }) })).json()) as any;
    expect(JSON.parse(res.result.content[0].text).events[1]).toEqual({ position: 2, id: '2', kind: 'wake', from: { sessionId: 's9', title: 'Docs' }, text: 'The session "Docs", created here, finished.\n\nAll written' });
  } finally {
    await own.close();
  }
});

test('session_read called with no arguments defaults to 40 events and pages via nextPosition until null', async () => {
  const many: Stored[] = Array.from({ length: 45 }, (_, i) => ({ sessionId: 's1', position: i + 1, kind: i % 2 === 0 ? 'user' : 'assistant', data: { text: `msg-${i + 1}` } }));
  const own = await startMcpServer({
    registry,
    tools: [sessionRead],
    sessions: { ...store, storedEvents: (id, { after, kinds, limit }) => many.filter((e) => e.sessionId === id && e.position > after && kinds.includes(e.kind)).slice(0, limit) },
  });
  try {
    const token = issue();
    const ask = async (args?: unknown) => {
      const res = (await (await fetch(own.url, { method: 'POST', headers: { authorization: `Bearer ${token}` }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'session_read', ...(args !== undefined && { arguments: args }) } }) })).json()) as any;
      return JSON.parse(res.result.content[0].text);
    };
    const first = await ask();
    expect(first.events).toHaveLength(40);
    expect(first.nextPosition).toBe(40);
    const second = await ask({ afterPosition: first.nextPosition });
    expect(second.events.map((e: any) => e.position)).toEqual([41, 42, 43, 44, 45]);
    expect(second.nextPosition).toBeNull();
  } finally {
    await own.close();
  }
});

test('session_read activity lists a tool call as one line with no output and never reasoning, and a long item is read whole in parts', async () => {
  const own = await startMcpServer({ registry, tools: [sessionRead], sessions: store });
  try {
    const token = issue();
    const ask = async (args?: unknown) => {
      const res = (await (await fetch(own.url, { method: 'POST', headers: { authorization: `Bearer ${token}` }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'session_read', ...(args !== undefined && { arguments: args }) } }) })).json()) as any;
      return { isError: res.result.isError as boolean, body: res.result.isError ? res.result.content[0].text : JSON.parse(res.result.content[0].text) };
    };
    const activity = await ask({ view: 'activity' });
    expect(activity.body.events.map((e: any) => [e.position, e.kind, e.text.slice(0, 20)])).toEqual([
      [1, 'user', 'hello'],
      [3, 'tool', 'Bash ls (ok)'],
      [5, 'tool', 'Read (running)'],
      [6, 'tool', 'Grep foo (err)'],
      [8, 'assistant', 'x'.repeat(20)],
      [9, 'user', '/review src'],
    ]);
    expect(JSON.stringify(activity.body)).not.toMatch(/SECRET|STDERR|private/);
    expect((await ask({ itemId: '3', view: 'activity' })).body).toEqual({ itemId: '3', text: 'Bash ls (ok)', nextTextOffset: null });
    expect((await ask({ itemId: '3' })).body).toEqual({ itemId: '3', text: 'Bash ls (ok)', nextTextOffset: null });

    const part1 = await ask({ itemId: '8' });
    expect(part1.body.text).toBe(longText.slice(0, 4000));
    expect(part1.body.nextTextOffset).toBe(4000);
    const part2 = await ask({ itemId: '8', textOffset: 4000 });
    expect(part2.body).toMatchObject({ nextTextOffset: 8000 });
    const part3 = await ask({ itemId: '8', textOffset: 8000 });
    expect(part3.body).toEqual({ itemId: '8', text: longText.slice(8000), nextTextOffset: null });
    expect((await ask({ itemId: '8', textOffset: 9000 })).body).toEqual({ itemId: '8', text: '', nextTextOffset: null });
    expect((await ask({ itemId: '8', textOffset: 50_000 })).body).toEqual({ itemId: '8', text: '', nextTextOffset: null });
  } finally {
    await own.close();
  }
});

test('session_read refuses a bad limit, position, offset or type, and another session or another session\'s item with the words of one that does not exist', async () => {
  const own = await startMcpServer({ registry, tools: [sessionRead], sessions: store });
  try {
    const token = issue();
    const ask = async (args?: unknown) => {
      const res = (await (await fetch(own.url, { method: 'POST', headers: { authorization: `Bearer ${token}` }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'session_read', ...(args !== undefined && { arguments: args }) } }) })).json()) as any;
      return { isError: res.result.isError as boolean, text: res.result.content[0].text as string };
    };
    for (const bad of [{ limit: 0 }, { limit: 101 }, { limit: 1.5 }, { afterPosition: -2 }, { afterPosition: 0.5 }, { textOffset: 0 }, { textOffset: 3 }, { itemId: '8', textOffset: -1 }, { itemId: '8', textOffset: 1.5 }, { view: 'reasoning' }, { extra: 1 }]) {
      const refused = await ask(bad);
      expect([bad, refused.isError]).toEqual([bad, true]);
      expect(refused.text).toMatch(/^Invalid arguments/);
    }
    const noSession = await ask({ sessionId: 's2' });
    expect(noSession).toEqual({ isError: true, text: 'There is no such session' });
    expect(await ask({ sessionId: 'ghost' })).toEqual(noSession);
    for (const itemId of ['10', '99', '2', '4', '7', 'abc', '-1', '1.0', '01']) expect(await ask({ itemId })).toEqual({ isError: true, text: 'There is no such item' }); // another session's, missing, reasoning, tool ends, not a position
    expect(await ask({ sessionId: 's2', itemId: '10' })).toEqual(noSession);
  } finally {
    await own.close();
  }
});

// ---- account_list ----

type Listed = { name: string; harness: string; account: string; found: boolean };
const roster: Listed[] = [
  { name: 'claude-edit', harness: 'claude', account: 'claude', found: true },
  { name: 'claude-read', harness: 'claude', account: 'claude', found: true },
  { name: 'codex', harness: 'codex', account: 'codex', found: true },
  { name: 'gone', harness: 'claude', account: 'other', found: false },
  { name: 'claude-auto', harness: 'claude', account: 'claude', found: true },
];
const configured: Record<string, Record<string, string>> = { 'claude-edit': { permissionMode: 'acceptEdits' }, 'claude-read': { permissionMode: 'dontAsk' }, codex: {}, gone: {}, 'claude-auto': { permissionMode: 'auto' } };
const offers: Record<string, { id: string; values: { id: string; label: string }[] }[]> = {
  'claude-edit': [{ id: 'model', values: [{ id: 'opus', label: 'Opus' }, { id: 'haiku', label: 'Haiku' }] }, { id: 'effort', values: [{ id: 'low', label: 'low' }, { id: 'high', label: 'high' }] }, { id: 'permissionMode', values: [{ id: 'default', label: 'Ask' }] }],
  'claude-read': [{ id: 'model', values: [{ id: 'sonnet', label: 'Sonnet' }] }],
};
let probed: string[];
const askAgents = async (caller: { harness: string; options: Record<string, string> }, args?: unknown, listed: Listed[] = roster) => {
  probed = [];
  const own = await startMcpServer({
    registry,
    tools: [accountList],
    sessions: {
      ...store,
      snapshot: (id) => ({ id, agent: 'caller', harness: caller.harness, folder: '/work', model: null, options: caller.options }),
      agents: () => listed,
      delegationRefusal: () => delegationRefusal(caller.harness, caller.options, '0.122.0'),
      agentOptions: (name) => configured[name] ?? {},
      offer: async (name) => {
        probed.push(name);
        if (name === 'codex') throw new Error('the probe said secret things');
        return offers[name] ?? [];
      },
    },
  });
  try {
    const res = (await (await fetch(own.url, { method: 'POST', headers: { authorization: `Bearer ${issue()}` }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'account_list', ...(args !== undefined && { arguments: args }) } }) })).json()) as any;
    return { isError: res.result.isError as boolean, text: res.result.content[0].text as string };
  } finally {
    await own.close();
  }
};

test('account_list says an Antigravity account cannot be handed a run, and gives it no run level', async () => {
  const listed = [...roster.slice(0, 1), { name: 'anti', harness: 'agy', account: 'agy', found: true }];
  const { text } = await askAgents({ harness: 'claude', options: { permissionMode: 'default' } }, undefined, listed);
  expect(JSON.parse(text).accounts).toEqual([
    { name: 'claude-edit', harness: 'claude', found: true, runLevel: 1 },
    { name: 'anti', harness: 'agy', found: true, notOffered: 'Sessions on Antigravity cannot start provider runs' },
  ]);
});

test('account_list shows a run level in every mode of the caller, up to 4 for a free one', async () => {
  const levels = async (caller: { harness: string; options: Record<string, string> }) => {
    const { accounts: listed } = JSON.parse((await askAgents(caller)).text);
    for (const account of listed) expect(account).not.toHaveProperty('notOffered');
    return listed.map((account: any) => account.runLevel);
  };
  // claude-edit is configured at 2, claude-read at 0, claude-auto at 3; codex and gone set no permission and take the caller's level 
  expect(await levels({ harness: 'claude', options: { permissionMode: 'auto' } })).toEqual([2, 0, 3, 3, 3]);
  expect(await levels({ harness: 'claude', options: { permissionMode: 'free' } })).toEqual([2, 0, 4, 4, 3]); // an agent that sets no permission takes the caller's
  expect(await levels({ harness: 'claude', options: { permissionMode: 'plan' } })).toEqual([0, 0, 0, 0, 0]);
  expect(await levels({ harness: 'claude', options: { permissionMode: 'dontAsk' } })).toEqual([0, 0, 0, 0, 0]);
  expect(await levels({ harness: 'codex', options: { permissionMode: 'acceptEdits' } })).toEqual([2, 0, 2, 2, 2]);
});

test('account_list answers notOffered with the words of the refusal and no runLevel when the caller may not delegate', async () => {
  const off: { harness: string; options: Record<string, string> }[] = [
    { harness: 'claude', options: { permissionMode: 'bypassPermissions' } },
    { harness: 'codex', options: { permissionMode: 'other' } },
  ];
  for (const caller of off) {
    const { accounts: listed } = JSON.parse((await askAgents(caller)).text);
    expect(listed).toHaveLength(5);
    for (const account of listed) {
      expect(account).not.toHaveProperty('runLevel');
      expect(account.notOffered).toBe(delegationRefusal(caller.harness, caller.options, '0.122.0'));
    }
    expect(listed[0].notOffered).toMatch(/off the permission scale/);
  }
});

test('account_list lists models and efforts from the probe only when asked, and says so for an agent whose probe fails or that is not found', async () => {
  const { accounts: listed } = JSON.parse((await askAgents({ harness: 'claude', options: { permissionMode: 'default' } }, { models: true })).text);
  expect(probed.sort()).toEqual(['claude-auto', 'claude-edit', 'claude-read', 'codex']); // a probe for an agent that is not found would only fail
  expect(listed[0]).toMatchObject({ name: 'claude-edit', models: [{ id: 'opus', label: 'Opus' }, { id: 'haiku', label: 'Haiku' }], efforts: ['low', 'high'] });
  expect(listed[1]).toMatchObject({ name: 'claude-read', models: [{ id: 'sonnet', label: 'Sonnet' }], efforts: [] });
  expect(listed[2]).toMatchObject({ name: 'codex', runLevel: 1, modelsUnavailable: 'The models of this account could not be listed' });
  expect(listed[2]).not.toHaveProperty('models');
  expect(JSON.stringify(listed)).not.toContain('secret');
  expect(listed[3]).toMatchObject({ name: 'gone', modelsUnavailable: expect.stringContaining('not found') });
});

test('provider_run_start is an actsAsSession tool: a token without act can neither list nor call it, one with act starts a run for its own session and gets its runId', async () => {
  expect(providerRunStart).toMatchObject({ name: 'provider_run_start', access: 'actsAsSession' });
  expect(providerRunStart.description).toContain('Hand a task over only when the person asked for another account');
  const withDelegate = await startMcpServer({ registry, tools: [providerRunStart], sessions: { host: 'box', hosts: noHosts, exists: () => true, showPage: async () => {}, live: () => true, delegationRefusal: () => undefined, startChild: async (parentId: string, args: unknown) => (started.push({ parentId, args }), { childId: 'child-1' }) } as any });
  try {
    const ask = async (token: string, method: string, params?: unknown) => (await (await fetch(withDelegate.url, { method: 'POST', headers: { authorization: `Bearer ${token}` }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method, ...(params !== undefined && { params }) }) })).json()) as any;
    const delegate = (token: string, args: unknown) => ask(token, 'tools/call', { name: 'provider_run_start', arguments: args });

    expect((await ask(issue(['read']), 'tools/list')).result.tools).toEqual([]);
    expect((await delegate(issue(['read']), { account: 'codex', task: 'review' })).result).toMatchObject({ isError: true, content: [{ text: 'This session may not use this tool' }] });
    expect(started).toEqual([]);

    const token = issue(['read', 'act']);
    const listed = (await ask(token, 'tools/list')).result.tools[0];
    expect(listed).toMatchObject({ name: 'provider_run_start', inputSchema: { required: ['task', 'account'], additionalProperties: false } });
    const answer = (await delegate(token, { account: 'codex', task: 'review the diff', model: 'gpt-5', requestId: 'r1' })).result;
    expect(answer).toEqual({ content: [{ type: 'text', text: '{"runId":"child-1"}' }], isError: false });
    expect(started).toEqual([{ parentId: 's1', args: { agent: 'codex', task: 'review the diff', model: 'gpt-5', requestId: 'r1' } }]);

    for (const args of [{ task: 'x' }, { account: 'a' }, { account: '', task: 'x' }, { account: 'a', task: '' }, { account: 'a'.repeat(101), task: 'x' }, { account: 'a', task: 'x'.repeat(64_001) }, { account: 'a', task: 'x', model: 'm'.repeat(101) }, { account: 'a', task: 'x', requestId: '' }, { account: 'a', task: 'x', requestId: 'r'.repeat(65) }, { account: 'a', task: 'x', level: 2 }, { agent: 'a', task: 'x' }]) {
      expect((await delegate(token, args)).result, JSON.stringify(args).slice(0, 60)).toMatchObject({ isError: true });
    }
    expect(started).toHaveLength(1);
    expect((await delegate(token, { account: 'a', task: 'x'.repeat(64_000), requestId: 'r'.repeat(64) })).result.isError).toBe(false);

    // the words of a refusal reach the agent as they are
    const refusing = await startMcpServer({ registry, tools: [providerRunStart], sessions: { host: 'box', hosts: noHosts, exists: () => true, showPage: async () => {}, live: () => true, delegationRefusal: () => undefined, startChild: async () => { throw new ChatRefused('session.children.full', 'This session already has 4 provider runs'); } } as any });
    try {
      const refused = (await (await fetch(refusing.url, { method: 'POST', headers: { authorization: `Bearer ${token}` }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'provider_run_start', arguments: { account: 'a', task: 'x' } } }) })).json()) as any;
      expect(refused.result).toMatchObject({ isError: true, content: [{ text: 'This session already has 4 provider runs' }] });
    } finally {
      await refusing.close();
    }
  } finally {
    await withDelegate.close();
  }
});

test('a delegation tool is listed and callable only while the session may delegate, and the call re-checks what the listing saw', async () => {
  expect(providerRunStart.delegation).toBe(true);
  let refusal: string | undefined;
  const own = await startMcpServer({ registry, tools: [providerRunStart, whoami], sessions: { host: 'box', hosts: noHosts, exists: () => true, showPage: async () => {}, live: () => true, delegationRefusal: () => refusal, startChild: async (parentId: string, args: unknown) => (started.push({ parentId, args }), { childId: 'child-1' }) } as any });
  try {
    const ask = async (method: string, params?: unknown) => (await (await fetch(own.url, { method: 'POST', headers: { authorization: `Bearer ${token}` }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method, ...(params !== undefined && { params }) }) })).json()) as any;
    const token = issue(['read', 'act']);
    const names = async () => (await ask('tools/list')).result.tools.map((tool: { name: string }) => tool.name);
    const start = async () => (await ask('tools/call', { name: 'provider_run_start', arguments: { account: 'codex', task: 'review' } })).result;

    expect(await names()).toEqual(['provider_run_start', 'test_whoami']);
    refusal = 'This session\'s options are off the permission scale, so a provider run cannot be given a level';
    expect(await names()).toEqual(['test_whoami']); // what reads stays
    expect(await start()).toMatchObject({ isError: true, content: [{ text: refusal }] });
    expect(started).toEqual([]);

    // the agent listed the tools while the mode asked, and the person changed it after: the call is the check that holds
    refusal = undefined;
    expect(await names()).toContain('provider_run_start');
    refusal = 'now it is off the scale';
    expect(await start()).toMatchObject({ isError: true, content: [{ text: 'now it is off the scale' }] });
    expect(started).toEqual([]);
    refusal = undefined;
    expect((await start()).isError).toBe(false);
    expect(started).toHaveLength(1);
  } finally {
    await own.close();
  }
});

test('session_read reads a child for its parent and a parent for its child, and refuses any other session with the words of one that does not exist', async () => {
  const family = (id: string, other: string) => (id === 's1' && other === 's2') || (id === 's2' && other === 's1'); // s1 is the parent of s2, s3 is a stranger
  const own = await startMcpServer({ registry, tools: [sessionRead], sessions: { ...store, exists: () => true, related: family } });
  try {
    const ask = async (token: string, args: unknown) => (await (await fetch(own.url, { method: 'POST', headers: { authorization: `Bearer ${token}` }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'session_read', arguments: args } }) })).json()) as any;
    const parent = issue(['read'], 's1');
    const child = issue(['read'], 's2', 'i2');
    expect((await ask(parent, { sessionId: 's2' })).result.content[0].text).toContain('not yours');
    expect((await ask(parent, { sessionId: 's2', itemId: '10' })).result).toMatchObject({ isError: false });
    expect((await ask(child, { sessionId: 's1' })).result.content[0].text).toContain('hello');
    const nowhere = (await ask(parent, { sessionId: 'nope' })).result;
    for (const refused of [nowhere, (await ask(issue(['read'], 's3', 'i3'), { sessionId: 's2' })).result, (await ask(issue(['read'], 's1', 'i4'), { sessionId: 's3' })).result]) {
      expect(refused).toEqual({ content: [{ type: 'text', text: 'There is no such session' }], isError: true });
    }
  } finally {
    await own.close();
  }
});

test('provider_run_wait is a readsAsSession tool that takes one to four ids and a timeout of 1 to 45 seconds, and answers what the host reports for its own session', async () => {
  const waited: unknown[] = [];
  const reports = [{ childId: 'c1', agent: 'a', state: 'done', message: 'ok' }];
  const own = await startMcpServer({ registry, tools: [providerRunWait], sessions: { host: 'box', hosts: noHosts, exists: () => true, showPage: async () => {}, live: () => true, waitChildren: async (...args: unknown[]) => (waited.push(args), reports) } as any });
  try {
    expect(providerRunWait).toMatchObject({ name: 'provider_run_wait', access: 'readsAsSession' });
    const token = issue(['read']);
    const wait = async (args: unknown) => (await (await fetch(own.url, { method: 'POST', headers: { authorization: `Bearer ${token}` }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'provider_run_wait', arguments: args } }) })).json()) as any;
    const listed = (await (await fetch(own.url, { method: 'POST', headers: { authorization: `Bearer ${token}` }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/list' }) })).json()) as any;
    expect(listed.result.tools.map((t: any) => t.name)).toEqual(['provider_run_wait']); // a token that only reads sees it

    expect((await wait({ runIds: ['c1'] })).result).toEqual({ content: [{ type: 'text', text: JSON.stringify({ runs: [{ runId: 'c1', account: 'a', state: 'done', message: 'ok' }] }) }], isError: false });
    expect((await wait({ runIds: ['c1', 'c2', 'c3', 'c4'], timeoutMs: 45000 })).result.isError).toBe(false);
    expect((await wait({ runIds: ['c1'], timeoutMs: 1000 })).result.isError).toBe(false);
    expect(waited).toEqual([['s1', ['c1'], 30000], ['s1', ['c1', 'c2', 'c3', 'c4'], 45000], ['s1', ['c1'], 1000]]);

    for (const args of [{ runIds: [] }, { runIds: ['1', '2', '3', '4', '5'] }, {}, { runIds: ['c1'], timeoutMs: 999 }, { runIds: ['c1'], timeoutMs: 45001 }, { runIds: ['c1'], timeoutMs: 1500.5 }, { runIds: [1] }, { runIds: ['c1'], more: true }]) {
      expect((await wait(args)).result, JSON.stringify(args)).toMatchObject({ isError: true });
    }
    expect(waited).toHaveLength(3);
  } finally {
    await own.close();
  }
});

test('session_wait is a readsAsSession tool that takes one to four session ids and a timeout of 1 to 45 seconds, and answers what the host reports for its own session', async () => {
  const waited: unknown[] = [];
  const reports = [{ id: 's2', state: 'done', message: 'ok' }];
  const own = await startMcpServer({ registry, tools: [sessionWait], sessions: { host: 'box', hosts: noHosts, exists: () => true, showPage: async () => {}, live: () => true, delegationRefusal: () => undefined, waitSessions: async (...args: unknown[]) => (waited.push(args), reports) } as any });
  try {
    expect(sessionWait).toMatchObject({ name: 'session_wait', access: 'readsAsSession', delegation: true });
    const token = issue(['read']);
    const wait = async (args: unknown) => (await (await fetch(own.url, { method: 'POST', headers: { authorization: `Bearer ${token}` }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'session_wait', arguments: args } }) })).json()) as any;

    expect((await wait({ sessionIds: ['s2'] })).result).toEqual({ content: [{ type: 'text', text: JSON.stringify({ sessions: reports }) }], isError: false });
    expect((await wait({ sessionIds: ['a', 'b', 'c', 'd'], timeoutMs: 45000 })).result.isError).toBe(false);
    expect(waited).toEqual([['s1', ['s2'], 30000], ['s1', ['a', 'b', 'c', 'd'], 45000]]);

    for (const args of [{ sessionIds: [] }, { sessionIds: ['1', '2', '3', '4', '5'] }, {}, { sessionIds: ['s2'], timeoutMs: 999 }, { sessionIds: ['s2'], timeoutMs: 45001 }, { sessionIds: [''] }, { runIds: ['s2'] }]) {
      expect((await wait(args)).result, JSON.stringify(args)).toMatchObject({ isError: true });
    }
    expect(waited).toHaveLength(2);
  } finally {
    await own.close();
  }
});

// ---- the names of the tools ----

test('the sessions MCP lists exactly the new names, and a call to an old name is unknown', async () => {
  const own = await startMcpServer({ registry, tools: mcpTools, sessions: { host: 'box', hosts: noHosts, exists: () => true, showPage: async () => {}, live: () => true, delegationRefusal: () => undefined } as any });
  try {
    const rpcOf = async (method: string, params?: unknown) => (await (await fetch(own.url, { method: 'POST', headers: { authorization: `Bearer ${issue(['read', 'act'])}` }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method, ...(params !== undefined && { params }) }) })).json()) as any;
    expect((await rpcOf('tools/list')).result.tools.map((tool: { name: string }) => tool.name)).toEqual(['capabilities', 'session_read', 'host_list', 'account_list', 'provider_run_start', 'provider_run_wait', 'provider_run_list', 'provider_run_stop', 'session_list', 'project_list', 'session_create', 'session_send', 'session_stop', 'session_wait', 'html_show']);
    for (const old of ['agents', 'sessions', 'delegate_start', 'delegate_wait', 'delegate_list', 'delegate_cancel']) {
      expect((await rpcOf('tools/call', { name: old, arguments: {} })).error).toEqual({ code: -32602, message: `Unknown tool ${old}` });
    }
  } finally {
    await own.close();
  }
});

test('a session that may not delegate is not offered session_wait', async () => {
  const own = await startMcpServer({ registry, tools: mcpTools, sessions: { host: 'box', hosts: noHosts, exists: () => true, showPage: async () => {}, live: () => true, delegationRefusal: () => 'Sessions on gemini cannot start provider runs' } as any });
  try {
    const listed = (await (await fetch(own.url, { method: 'POST', headers: { authorization: `Bearer ${issue(['read', 'act'])}` }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/list' }) })).json()) as any;
    expect(listed.result.tools.map((tool: { name: string }) => tool.name)).not.toContain('session_wait');
  } finally {
    await own.close();
  }
});

test('provider_run_list and provider_run_stop speak of runs, and provider_run_stop takes runId and no childId', async () => {
  const stopped: unknown[] = [];
  const own = await startMcpServer({
    registry,
    tools: [providerRunList, providerRunStop],
    sessions: { host: 'box', hosts: noHosts, exists: () => true, showPage: async () => {}, live: () => true, delegationRefusal: () => undefined, listChildren: () => [{ childId: 'c1', agent: 'codex', state: 'working' }], cancelChild: async (...args: unknown[]) => (stopped.push(args), { childId: 'c1', agent: 'codex', state: 'interrupted' }) } as any,
  });
  try {
    const token = issue(['read', 'act']);
    const ask = async (name: string, args: unknown) => (await (await fetch(own.url, { method: 'POST', headers: { authorization: `Bearer ${token}` }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name, arguments: args } }) })).json()) as any;
    expect(JSON.parse((await ask('provider_run_list', {})).result.content[0].text)).toEqual({ runs: [{ runId: 'c1', account: 'codex', state: 'working' }] });
    expect(JSON.parse((await ask('provider_run_stop', { runId: 'c1' })).result.content[0].text)).toEqual({ runId: 'c1', account: 'codex', state: 'interrupted' });
    expect(stopped).toEqual([['s1', 'c1']]);
    expect((await ask('provider_run_stop', { childId: 'c1' })).result.isError).toBe(true);
  } finally {
    await own.close();
  }
});

// ---- host ----

test('session_list works on this host only, and session_create on this one or an allowed one', async () => {
  const created: unknown[] = [];
  const own = await startMcpServer({
    registry,
    tools: [accountList, sessionList, sessionCreate],
    sessions: {
      ...store,
      snapshot: (id) => ({ id, agent: 'caller', harness: 'claude', folder: '/work', model: null, options: { permissionMode: 'default' } }),
      listSessions: () => [],
      createSession: async (...args: unknown[]) => (created.push(args), { sessionId: 'new-1' }),
    },
  });
  try {
    const token = issue(['read', 'act']);
    const ask = async (name: string, args: unknown) => (await (await fetch(own.url, { method: 'POST', headers: { authorization: `Bearer ${token}` }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name, arguments: args } }) })).json()) as any;
    const calls: [string, Record<string, unknown>][] = [['session_list', {}], ['session_create', { task: 'do it' }]];
    for (const [name, args] of calls) {
      expect((await ask(name, args)).result.isError, name).toBe(false); // left out, it is this host
      expect((await ask(name, { ...args, host: 'box' })).result.isError, name).toBe(false);
    }
    const refusal = async (name: string, args: Record<string, unknown>) => (await ask(name, { ...args, host: 'elsewhere' })).result.content[0].text;
    expect(await refusal('session_list', {})).toBe('Only the sessions of this host are listed: leave host out, or name this one, "box", not "elsewhere"');
    expect(await refusal('session_create', { task: 'do it' })).toBe('This server may not use a host named "elsewhere"; the person can allow it by naming it with @');
    // the refused one created nothing, and `account` reaches the host as the agent it is
    expect(created).toHaveLength(2);
    await ask('session_create', { task: 'x', account: 'codex', host: 'box' });
    expect(created.at(-1)).toEqual(['s1', { task: 'x', agent: 'codex' }]);
    expect((await ask('session_create', { task: 'x', agent: 'codex' })).result.isError).toBe(true);
  } finally {
    await own.close();
  }
});

// ---- other hosts ----

const miniId = '11111111-1111-4111-8111-111111111111';
const twinId = '22222222-2222-4222-8222-222222222222';
const hostToken = 't'.repeat(64);

const remoteHost = (serverId: string, answers: FakeRemoteHost['answers'] = {}) => Object.assign(new FakeRemoteHost(), { serverId, answers });
const offering = (...agents: { name: string; harness: string; found: boolean }[]) => ({ offers: () => ({ rev: 'r', createSession: true, agents: agents.map((agent) => ({ ...agent, account: agent.name })), accounts: [] }) });

/** The MCP server of a host called `box` that may use `fakes`, by the name each is under. */
async function withHosts(fakes: Record<string, FakeRemoteHost>, options: { allowed?: AllowedHost[]; read?: () => AllowedHost[]; connect?: ConnectHost; ownId?: string } = {}) {
  const allowed = options.allowed ?? Object.entries(fakes).map(([name, fake]) => ({ serverId: fake.serverId, name, address: `ws://${name}.ts.net`, token: hostToken }));
  const connect: ConnectHost = options.connect ?? ((target, notice) => fakes[allowed.find((host) => host.address === target.address)!.name]!.connect(target, notice));
  const hosts = createOtherHosts({ clock, name: 'box', ownId: () => options.ownId ?? null, allowed: options.read ?? (() => allowed), connect });
  const own = await startMcpServer({
    registry,
    tools: [hostList, accountList, projectList],
    sessions: { ...store, hosts, delegationRefusal: () => undefined, agents: () => [{ name: 'claude', harness: 'claude', account: 'claude', found: true }], snapshot: (id) => ({ id, agent: 'claude', harness: 'claude', folder: '/work', model: null, options: { permissionMode: 'default' } }) },
  });
  const token = issue(['read']);
  const ask = async (name: string, args: unknown = {}) => {
    const res = (await (await fetch(own.url, { method: 'POST', headers: { authorization: `Bearer ${token}` }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name, arguments: args } }) })).json()) as any;
    return { isError: res.result.isError as boolean, text: res.result.content[0].text as string };
  };
  const answer = async (name: string, args?: unknown) => {
    const { isError, text } = await ask(name, args);
    expect(isError, text).toBe(false);
    expect(text).not.toContain(hostToken);
    expect(text).not.toContain('.ts.net');
    return JSON.parse(text);
  };
  return { ask, answer, close: own.close };
}

test('host_list answers this host and the allowed ones at once, a down, slow or older one said as such and holding up nothing', async () => {
  const mini = remoteHost(miniId, offering({ name: 'codex', harness: 'codex', found: false }, { name: 'goose', harness: 'goose', found: true }));
  const down = Object.assign(remoteHost('d0000000-0000-4000-8000-000000000000'), { unreachable: 'unreachable' as const });
  const older = Object.assign(remoteHost('d0000000-0000-4000-8000-000000000001'), { unreachable: 'incompatible' as const });
  const renewed = Object.assign(remoteHost('d0000000-0000-4000-8000-000000000002'), { unreachable: 'token' as const });
  const slow = remoteHost('d0000000-0000-4000-8000-000000000003', { offers: () => new Promise(() => {}) });
  // one of the same protocol from before it took sessions of another host
  const behind = remoteHost('d0000000-0000-4000-8000-000000000004', { offers: () => ({ rev: 'r', agents: [], accounts: [] }) });
  const h = await withHosts({ Slow: slow, Mini: mini, Down: down, Older: older, Renewed: renewed, Behind: behind });
  try {
    const listing = h.answer('host_list');
    // the others are asked while the slow one, listed first, still has not answered
    await vi.waitFor(() => expect([slow.requests.length, mini.requests.length]).toEqual([1, 1]));
    await clock.advance(10_000);
    expect((await listing).hosts).toEqual([
      { name: 'box', thisHost: true, answers: true, versionFits: true, accounts: [{ name: 'claude', harness: 'claude', found: true }] },
      { name: 'Slow', id: slow.serverId, answers: false, problem: 'That host does not answer at this address' },
      { name: 'Mini', id: miniId, answers: true, versionFits: true, accounts: [{ name: 'codex', harness: 'codex', found: false }, { name: 'goose', harness: 'goose', found: true, notOffered: 'Sessions on Goose take no work from another session' }] },
      { name: 'Down', id: down.serverId, answers: false, problem: 'That host does not answer at this address' },
      { name: 'Older', id: older.serverId, answers: true, versionFits: false, problem: 'That host runs a version of Carrier that does not fit this one; update both' },
      { name: 'Renewed', id: renewed.serverId, answers: true, problem: '"Renewed" refused its token; ask the person to name it with @ again, which sends the new one' },
      { name: 'Behind', id: behind.serverId, answers: true, versionFits: false, problem: 'That host runs a version of Carrier that does not fit this one; update both' },
    ]);
    expect([mini.connections, slow.connections]).toEqual([0, 0]);
    expect(mini.targets).toEqual([{ address: 'ws://Mini.ts.net', token: hostToken }]);
  } finally {
    await h.close();
  }
});

test('a connection that opens after the answer gave up on it is closed and asked nothing', async () => {
  const late = remoteHost(miniId, offering());
  let open!: () => void;
  const opened = new Promise<void>((resolve) => (open = resolve));
  let connecting = false;
  const h = await withHosts({ Late: late }, { connect: async (target) => ((connecting = true), await opened, late.connect(target)) });
  try {
    const listing = h.answer('host_list');
    await vi.waitFor(() => expect(connecting).toBe(true));
    await clock.advance(10_000);
    expect((await listing).hosts[1]).toMatchObject({ name: 'Late', answers: false });
    open();
    await vi.waitFor(() => expect(late.targets).toHaveLength(1));
    await vi.waitFor(() => expect(late.connections).toBe(0));
    expect(late.requests).toEqual([]);
  } finally {
    await h.close();
  }
});

test('account_list of an allowed host answers its accounts, with models when asked, and nothing about provider runs', async () => {
  let hanging = false;
  const mini = remoteHost(miniId, {
    ...offering({ name: 'stuck', harness: 'claude', found: true }, { name: 'codex', harness: 'codex', found: true }, { name: 'gone', harness: 'claude', found: false }, { name: 'broken', harness: 'claude', found: true }),
    agentOptions: ({ agent }) => {
      if (agent === 'broken') throw new RequestRefused('no', 'agent.noRunner');
      if (agent === 'stuck') return new Promise(() => (hanging = true));
      return { options: [{ id: 'model', label: 'Model', current: 'gpt', values: [{ id: 'gpt', label: 'GPT' }] }, { id: 'effort', label: 'Effort', current: 'low', values: [{ id: 'low', label: 'low' }] }], commands: [] };
    },
  });
  const h = await withHosts({ Mini: mini });
  try {
    const plain = [{ name: 'stuck', harness: 'claude', found: true }, { name: 'codex', harness: 'codex', found: true }, { name: 'gone', harness: 'claude', found: false }, { name: 'broken', harness: 'claude', found: true }];
    expect(await h.answer('account_list', { host: 'Mini' })).toEqual({ accounts: plain });
    expect(mini.requests.map((request) => request.cmd)).toEqual(['offers']);

    const listing = h.answer('account_list', { host: miniId, models: true });
    // only the hung probe is still connected once the others have their answer
    await vi.waitFor(() => expect([hanging, mini.connections]).toEqual([true, 1]));
    await clock.advance(30_000);
    expect((await listing).accounts).toEqual([
      { ...plain[0], modelsUnavailable: 'The models of this account could not be listed' },
      { ...plain[1], models: [{ id: 'gpt', label: 'GPT' }], efforts: ['low'] },
      { ...plain[2], modelsUnavailable: 'This account is not found on that host' },
      { ...plain[3], modelsUnavailable: 'The models of this account could not be listed' },
    ]);
    expect(mini.connections).toBe(0);
  } finally {
    await h.close();
  }
});

test('project_list of an allowed host answers its projects, without the hidden ones', async () => {
  const mini = remoteHost(miniId, {
    listProjects: () => ({
      rev: 'r',
      projects: [
        { path: '~/code/app', origin: 'cloned', tags: ['work'], status: 'ok', isGit: true, repo: 'a/b' },
        { path: '/srv/notes', name: 'Notes', origin: 'added', status: 'notFound', isGit: false, repo: null },
        { path: '/srv/tucked', origin: 'added', hidden: true, status: 'ok', isGit: false, repo: null },
      ],
    }),
  });
  const h = await withHosts({ Mini: mini });
  try {
    expect(await h.answer('project_list', { host: 'Mini' })).toEqual({
      projects: [
        { name: 'app', folder: '~/code/app', tags: ['work'], repository: true, folderPresent: true },
        { name: 'Notes', folder: '/srv/notes', tags: [], repository: false, folderPresent: false },
      ],
    });
    expect(mini.connections).toBe(0);
  } finally {
    await h.close();
  }
});

test('a host that cannot be used is refused in words: not allowed, a shared name, a renewed token, another server, a refusal and a reply of another shape', async () => {
  const mini = remoteHost(miniId);
  const twin = remoteHost(twinId, offering({ name: 'twin', harness: 'claude', found: true }));
  const allowed = [
    { serverId: miniId, name: 'Mini', address: 'ws://mini.ts.net' },
    { serverId: twinId, name: 'Mini', address: 'ws://twin.ts.net' },
    { serverId: 'd0000000-0000-4000-8000-000000000009', name: 'Moved', address: 'ws://mini.ts.net' },
  ];
  const h = await withHosts({}, { allowed, connect: (target) => (target.address === 'ws://twin.ts.net' ? twin : mini).connect(target) });
  const refused = async (name: string, args: unknown) => {
    const { isError, text } = await h.ask(name, args);
    expect(isError, text).toBe(true);
    return text;
  };
  try {
    for (const name of ['account_list', 'project_list']) {
      expect(await refused(name, { host: 'elsewhere' })).toBe('This server may not use a host named "elsewhere"; the person can allow it by naming it with @');
      expect(await refused(name, { host: 'Mini' })).toBe(`Several hosts are named "Mini"; repeat the call with the id of one as host: ${miniId}, ${twinId}`);
    }
    expect((await h.answer('account_list', { host: twinId })).accounts).toEqual([{ name: 'twin', harness: 'claude', found: true }]);
    expect(await refused('account_list', { host: 'Moved' })).toBe('That address answers as another server');
    expect(await refused('project_list', { host: miniId })).toBe('"Mini" refused the request (request.invalid); check it on that host');
    mini.answers.listProjects = () => ({ projects: [{ path: 7 }] });
    expect(await refused('project_list', { host: miniId })).toBe('"Mini" answered with something this server does not understand');
    mini.unreachable = 'token';
    expect(await refused('account_list', { host: miniId })).toBe('"Mini" refused its token; ask the person to name it with @ again, which sends the new one');
    expect(mini.connections).toBe(0);
  } finally {
    await h.close();
  }
});

test('this host is host left out, its id or its name, unless an allowed host shares the name', async () => {
  const ownId = 'd0000000-0000-4000-8000-00000000000a';
  const other = remoteHost(miniId, offering());
  const alone = await withHosts({ Mini: other }, { ownId });
  try {
    const here = await alone.answer('account_list');
    for (const host of ['box', ownId]) expect(await alone.answer('account_list', { host })).toEqual(here);
    expect(other.targets).toEqual([]);
  } finally {
    await alone.close();
  }
  const shared = await withHosts({ box: other }, { ownId });
  try {
    expect((await shared.ask('account_list', { host: 'box' })).text).toBe(`This host and another are both named "box"; leave host out for this one, or repeat the call with the id of the other as host: ${miniId}`);
    expect((await shared.answer('account_list', { host: miniId })).accounts).toEqual([]);
    expect((await shared.answer('account_list')).accounts).toHaveLength(1);
  } finally {
    await shared.close();
  }
});

test('a damaged list of allowed hosts leaves this host usable and gives an agent no path to the file', async () => {
  const root = realpathSync(mkdtempSync(join(tmpdir(), 'dl-')));
  const path = sessionsPlacesOf(root).allowedHosts;
  mkdirSync(dirname(path), { recursive: true });
  writeFileSync(path, `{"hosts":[{"token":"${hostToken}"`);
  const ownId = 'd0000000-0000-4000-8000-00000000000a';
  const h = await withHosts({}, { ownId, read: createAllowedHosts({ folder: root, connect: new FakeRemoteHost().connect }).read });
  const unreadable = 'The list of the other hosts this server may use cannot be read; only this host can be used until the person fixes it';
  try {
    const here = await h.answer('account_list');
    for (const host of ['box', ownId]) expect(await h.answer('account_list', { host })).toEqual(here);
    expect(await h.answer('host_list')).toMatchObject({ hosts: [{ name: 'box', thisHost: true }], problem: unreadable });
    for (const name of ['account_list', 'project_list']) expect(await h.ask(name, { host: 'Mini' })).toEqual({ isError: true, text: unreadable });
  } finally {
    await h.close();
    rmSync(root, { recursive: true, force: true });
  }
});

// ---- session_create on another host ----

test('session_create on another host creates there, and what is missing creates nothing and says what that host has instead', async () => {
  const root = realpathSync(mkdtempSync(join(tmpdir(), 'far-')));
  vi.stubEnv('CARRIER_HOME', root);
  const project = join(root, 'app');
  mkdirSync(project);
  writeFileSync(join(root, 'projects.json'), JSON.stringify({ projects: [{ path: project, name: 'App', origin: 'added' }] }));
  writeFileSync(join(root, 'providers.json'), JSON.stringify({ providers: { claude: { harness: 'claude' }, codex: { harness: 'codex' } } }));
  // the other host is a real sessions service behind the fake connection, answering as its socket does
  const claude = new FakeChatRunner();
  claude.setup = (conversation) => void (conversation.options = [{ id: 'model', label: 'Model', values: [{ id: 'opus', label: 'Opus' }], current: 'opus' }]);
  const farDb = openSessionsDatabase(join(root, 'far.db'));
  const git = new FakeGit();
  const far = createSessions({ db: farDb, agents: () => chatAgentsOf(undefined), clock, runners: { claude }, env: {}, git, projects: fakeProjects(git, clock), binaryFound: (command) => command === 'claude', ages: () => ({ archiveAfterDays: 15, deleteAfterDays: 30 }), onLiveChange: () => {} });
  const mini = remoteHost(miniId, {
    offers: () => far.offers(),
    createSession: (fields) =>
      far.createSession(fields as Parameters<typeof far.createSession>[0]).catch((error: ChatRefused) => {
        throw new RequestRefused(error.message, error.code, error.params);
      }),
  });
  const allowed = [{ serverId: miniId, name: 'Mini', address: 'ws://mini.ts.net', token: hostToken }];
  const hosts = createOtherHosts({ clock, name: 'box', allowed: () => allowed, connect: mini.connect });
  const nearDb = openSessionsDatabase(join(root, 'near.db'));
  const elsewhere = createElsewhere({ db: nearDb, hosts, ownId: () => twinId, limit: 4, workingHere: () => 0, guard: () => {}, clock, ended: () => {}, needsYou: () => {}, changed: () => {}, rowsChanged: () => {} });
  const own = await startMcpServer({ registry, tools: [sessionCreate], sessions: { ...store, hosts, delegationRefusal: () => undefined, createSessionOn: (host, caller, { account = 'claude', ...args }) => elsewhere.create(caller, host, { ...args, account }) } });
  const token = issue(['read', 'act']);
  const ask = async (args: object) => {
    const res = (await (await fetch(own.url, { method: 'POST', headers: { authorization: `Bearer ${token}` }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'session_create', arguments: { task: 'do it', host: 'Mini', project: 'App', ...args } } }) })).json()) as any;
    return { isError: res.result.isError as boolean, text: res.result.content[0].text as string };
  };
  const nothing = async (args: object) => {
    const { isError, text } = await ask(args);
    expect(isError, text).toBe(true);
    expect(text).not.toContain(hostToken);
    return text.replace('Nothing was created on "Mini": ', '');
  };
  try {
    expect(await nothing({ account: 'astra' })).toBe('There is no account named "astra" on that host; it has: claude, codex');
    expect(await nothing({ account: 'codex' })).toBe('The program of the account "codex" is not found on that host; the accounts whose program is there: claude');
    expect(await nothing({ model: 'gpt' })).toBe('"gpt" is not a model of the agent "claude"; it lists: opus');
    expect(await nothing({ effort: 'high' })).toBe('"high" is not a reasoning effort of the agent "claude"; it lists: none');
    expect(await nothing({ project: 'Site' })).toBe(`That host has no registered project named or located at "Site"; it has: App (${project})`);
    expect(await nothing({ project: undefined })).toBe(`With no project, and no GitHub repository of the asking session to match, nothing is created: name one of the projects of that host: App (${project})`);
    mini.unreachable = 'unreachable';
    expect(await nothing({})).toBe('That host does not answer at this address; host_list says which hosts can take it');
    mini.unreachable = 'incompatible';
    expect(await nothing({})).toBe('That host runs a version of Carrier that does not fit this one; update both; host_list says which hosts can take it');
    expect(farDb.$client.prepare('select count(*) n from sessions').get()).toEqual({ n: 0 });
    mini.unreachable = undefined;
    const { text } = await ask({});
    expect(JSON.parse(text)).toEqual({ sessionId: expect.any(String), host: 'Mini', serverId: miniId });
    expect(far.list({}).sessions).toEqual([expect.objectContaining({ id: JSON.parse(text).sessionId, folder: project, origin: { serverId: twinId, sessionId: 's1' } })]);
    await vi.waitFor(() => expect(claude.conversations.at(-1)!.sent).toHaveLength(1));
  } finally {
    await own.close();
    await far.closeAll();
    farDb.$client.close();
    nearDb.$client.close();
    vi.unstubAllEnvs();
    rmSync(root, { recursive: true, force: true });
  }
});

// ---- project_list ----

test('project_list lists the entries of projects.json at each call, without the hidden ones, and is offered only where session_create is', async () => {
  const root = realpathSync(mkdtempSync(join(tmpdir(), 'pl-')));
  vi.stubEnv('CARRIER_HOME', root);
  const write = (projects: unknown[]) => writeFileSync(join(root, 'projects.json'), JSON.stringify({ projects }));
  let delegationRefusal: string | undefined;
  const own = await startMcpServer({ registry, tools: [projectList], sessions: { host: 'box', hosts: noHosts, exists: () => true, showPage: async () => {}, live: () => true, delegationRefusal: () => delegationRefusal } as any });
  try {
    const repo = join(root, 'repo');
    const plain = join(root, 'plain');
    mkdirSync(join(repo, '.git'), { recursive: true });
    mkdirSync(join(repo, 'packages', 'web'), { recursive: true });
    mkdirSync(plain);
    const token = issue(['read']); // a reading token, no `act`
    const ask = async (args: unknown = {}) => (await (await fetch(own.url, { method: 'POST', headers: { authorization: `Bearer ${token}` }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'project_list', arguments: args } }) })).json()) as any;
    const answer = async (args?: unknown) => JSON.parse((await ask(args)).result.content[0].text);

    expect(await answer()).toEqual({ projects: [] }); // no file, no projects
    write([
      { path: repo, name: 'Repo', origin: 'added', tags: ['work'] },
      { path: join(repo, 'packages', 'web'), name: 'Web', origin: 'added', tags: [] },
      { path: plain, origin: 'created', tags: [] },
      { path: join(root, 'gone'), name: 'Gone', origin: 'added', tags: [] },
      { path: join(root, 'tucked'), name: 'Tucked', origin: 'added', hidden: true, tags: [] },
    ]);
    expect(await answer({ host: 'box' })).toEqual({
      projects: [
        { name: 'Repo', folder: repo, tags: ['work'], repository: true, folderPresent: true },
        { name: 'Web', folder: join(repo, 'packages', 'web'), tags: [], repository: true, folderPresent: true }, // inside a repository, as createSession reads it
        { name: 'plain', folder: plain, tags: [], repository: false, folderPresent: true },
        { name: 'Gone', folder: join(root, 'gone'), tags: [], repository: false, folderPresent: false },
      ],
    });
    // added and removed after the host started: the next answer has it
    write([{ path: plain, name: 'Only', origin: 'added' }]);
    expect((await answer()).projects.map((p: { name: string }) => p.name)).toEqual(['Only']);
    // a file that does not match is refused with words, and another host is not reachable
    writeFileSync(join(root, 'projects.json'), '{ nope');
    expect((await ask()).result.isError).toBe(true);
    expect((await ask({ host: 'elsewhere' })).result.isError).toBe(true);
    // where session_create is not offered (a provider run, a mode that does not delegate) the list is neither listed nor answered
    write([{ path: plain, name: 'Only', origin: 'added' }]);
    delegationRefusal = 'A provider run cannot delegate';
    expect((await ask()).result).toEqual({ content: [{ type: 'text', text: 'A provider run cannot delegate' }], isError: true });
    const listed = await (await fetch(own.url, { method: 'POST', headers: { authorization: `Bearer ${token}` }, body: JSON.stringify({ jsonrpc: '2.0', id: 2, method: 'tools/list' }) })).json() as any;
    expect(listed.result.tools.map((tool: { name: string }) => tool.name)).not.toContain('project_list');
  } finally {
    await own.close();
    vi.unstubAllEnvs();
    rmSync(root, { recursive: true, force: true });
  }
});

test('project_list reads as the session, like session_list and account_list, but is offered only where session_create is', () => {
  expect(projectList.access).toBe(sessionList.access);
  expect(projectList.delegation).toBe(true); // offered only where session_create is: a provider run is served neither
  expect(mcpTools).toContain(projectList);
});

// ---- session_create with a project ----

test('session_create resolves project against projects.json at each call: a listed name or any entry\'s exact folder, and refuses what is no entry, a shared name and a folder that is gone', async () => {
  const root = realpathSync(mkdtempSync(join(tmpdir(), 'sc-')));
  vi.stubEnv('CARRIER_HOME', root);
  const write = (projects: unknown[]) => writeFileSync(join(root, 'projects.json'), JSON.stringify({ projects }));
  const created: unknown[] = [];
  const own = await startMcpServer({ registry, tools: [sessionCreate], sessions: { ...store, createSession: async (id: string, args: { projectFolder?: string | (() => string) }) => (created.push([id, { ...args, ...(typeof args.projectFolder === 'function' && { projectFolder: args.projectFolder() }) }]), { sessionId: 'new-1' }) } });
  try {
    const [app, other, twin, tucked, loose] = ['app', 'other', 'twin', 'tucked', 'loose'].map((name) => join(root, name)) as [string, string, string, string, string];
    for (const folder of [app, other, twin, tucked, loose]) mkdirSync(folder);
    const token = issue(['read', 'act']);
    const ask = async (project: unknown) => (await (await fetch(own.url, { method: 'POST', headers: { authorization: `Bearer ${token}` }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'session_create', arguments: { task: 'do it', project } } }) })).json()) as any;
    const refused = async (project: string) => (await ask(project)).result;

    write([{ path: app, name: 'App', origin: 'added' }]);
    expect((await ask('App')).result.isError).toBe(false);
    expect((await ask(app)).result.isError).toBe(false);
    expect(created).toEqual([['s1', { task: 'do it', projectFolder: app }], ['s1', { task: 'do it', projectFolder: app }]]);

    // a project added a minute ago works, one removed is refused, and a folder that exists but is no entry never does
    write([{ path: app, name: 'App', origin: 'added' }, { path: other, origin: 'created' }]);
    expect((await ask('other')).result.isError).toBe(false); // the folder's name when the entry has none
    created.length = 0;
    write([{ path: other, origin: 'created' }]);
    expect(await refused('App')).toEqual({ content: [{ type: 'text', text: 'There is no registered project named or located at "App"; list them with project_list' }], isError: true });
    for (const project of [app, loose, 'nothing', `${other}/`, join(other, '..', 'app')]) expect((await refused(project)).content[0].text, project).toBe(`There is no registered project named or located at "${project}"; list them with project_list`);
    expect(created).toEqual([]);

    // two entries with one name: the answer carries both folders, and one of them resolves it
    write([{ path: app, name: 'Same', origin: 'added' }, { path: twin, name: 'Same', origin: 'added' }]);
    const ambiguous = await refused('Same');
    expect(ambiguous.isError).toBe(true);
    expect(ambiguous.content[0].text).toBe(`Several projects are named "Same"; repeat the call with the folder of one as project: ${app}, ${twin}`);
    expect((await ask(twin)).result.isError).toBe(false);
    expect(created).toEqual([['s1', { task: 'do it', projectFolder: twin }]]);

    // two entries that spell one folder are one project, not an ambiguity
    created.length = 0;
    vi.stubEnv('HOME', root);
    write([{ path: '~/app', name: 'Dup', origin: 'added' }, { path: app, name: 'Dup', origin: 'added' }]);
    expect((await ask('Dup')).result.isError).toBe(false);
    expect(created).toEqual([['s1', { task: 'do it', projectFolder: app }]]);

    // a hidden one resolves by its exact folder and never by its name
    created.length = 0;
    write([{ path: tucked, name: 'Tucked', origin: 'added', hidden: true }]);
    expect((await refused('Tucked')).isError).toBe(true);
    expect((await ask(tucked)).result.isError).toBe(false);
    expect(created).toEqual([['s1', { task: 'do it', projectFolder: tucked }]]);

    // an entry whose folder is gone, and a file that does not match
    created.length = 0;
    write([{ path: join(root, 'gone'), name: 'Gone', origin: 'added' }]);
    expect(await refused('Gone')).toEqual({ content: [{ type: 'text', text: `The folder of the project "Gone" is gone: ${join(root, 'gone')}` }], isError: true });
    writeFileSync(join(root, 'projects.json'), '{ nope');
    expect((await refused('Gone')).isError).toBe(true);
    expect(created).toEqual([]);
  } finally {
    await own.close();
    vi.unstubAllEnvs();
    rmSync(root, { recursive: true, force: true });
  }
});
