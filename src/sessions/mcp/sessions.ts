import { z } from 'zod';
import { defineTool } from '../mcp.ts';
import { chatCaps } from '../transcript.ts';
import { hostInput, ownHostOnly } from './host.ts';
import { resolveProject } from './projects.ts';

// The other sessions of the person. Their list is open to a session with no parent; one is read, written to or stopped only when the person named it
// or this session created it (ADR 0089), and create, write and stop only in a turn that a message of the person started (ADR 0090).

const name = z.string().min(1).max(100);
const requestId = z.string().min(1).max(64).optional();

export const sessionList = defineTool({
  name: 'session_list',
  description:
    'Lists the person\'s other sessions, the most recently active first, each with its id, title, repository, agent, state (idle, working, waiting_approval or preparing) and reachable. ' +
    'You can read (session_read), write to (session_send) and stop (session_stop) only a reachable one: one the person named with @ in this conversation, or one you created on this host. One you created on another host is not listed. ' +
    'To reach another, ask the person to name it with @. host is optional and takes only this session\'s own host.',
  access: 'readsAsSession',
  input: z.strictObject({ host: hostInput }),
  handler: ({ host }, { sessionId, sessions }) => {
    ownHostOnly(host, sessions.hosts);
    return { sessions: sessions.listSessions(sessionId) };
  },
});

export const sessionCreate = defineTool({
  name: 'session_create',
  description:
    'Creates a new session the person sees in their list and can go on with, in the project project names or else in this session\'s repository (a worktree of its own when that is a git repository, the folder itself when it is not; a scratch session has none, so it makes another scratch session with a folder of its own), with the task as its first message, and answers its id at once. ' +
    'Only when the person asks for a new session; to hand a task to another account and wait for its answer, use provider_run_start. ' +
    'It runs on this session\'s account unless account names another (see account_list), and starts at the higher of this session\'s permission and the person\'s default for that account. Pass model and effort only when the person asked for them. ' +
    'host is optional: an allowed host of host_list creates the session there. Without project it is the one registered there with the same GitHub repository as this session\'s, when exactly one is; else nothing is created and the refusal lists the projects (as project_list with that host does) for you to ask which. The account, model and project are that host\'s, it starts with the permissions set there for new sessions of that account whatever this session\'s are, and in a git repository it works in a new worktree cut from the default branch, which holds only what was pushed. ' +
    'From another host the answer comes back the same way, also when either host was off meanwhile, so never wait or poll for it; session_wait, session_read, session_send and session_stop do not reach that session. ' +
    'When its first task ends, well or not, you are woken once with its answer, as a message from that session\'s agent; to wait for several sessions at once, use session_wait. Pass wake: false when the person is moving a subject to that session to go on there: you are not woken and no answer comes back. At most four created sessions can be working at once, on all hosts together.',
  access: 'actsAsSession',
  delegation: true,
  input: z.strictObject({ task: z.string().min(1).max(chatCaps.message), host: hostInput, account: name.optional(), model: name.optional(), effort: name.optional(), project: z.string().min(1).max(1000).optional().describe('The name of a project of project_list, or its exact folder. Without it the session is created in this session\'s repository, or as another scratch session when this one is a scratch session.'), requestId, wake: z.boolean().optional() }),
  handler: ({ host, account, project, ...args }, { sessionId, sessions }) => {
    const other = sessions.hosts.find(host);
    if (other !== undefined) return sessions.createSessionOn(other, sessionId, { ...args, account, project });
    return sessions.createSession(sessionId, { ...args, ...(account !== undefined && { agent: account }), ...(project !== undefined && { projectFolder: () => resolveProject(project) }) });
  },
});

/** Waits for sessions the caller reaches, as `provider_run_wait` waits for runs; the longest wait is under every MCP timeout found for Claude and Codex. */
export const sessionWait = defineTool({
  name: 'session_wait',
  description:
    'Waits for reachable sessions of this host, usually ones you created, up to timeoutMs (1000 to 45000, default 30000), and answers as soon as none of them is working or being prepared; one that waits for the person to approve something counts as stopped. ' +
    'Each session answers with its state: working, needs_approval, done (with message, its last assistant text up to 4000 characters), error (its preparation or its turn failed) or interrupted. Call again while one is working; never wait with sleep. A session on another host cannot be waited for: its answer wakes you by itself.',
  access: 'readsAsSession',
  delegation: true,
  input: z.strictObject({ sessionIds: z.array(name).min(1).max(4), timeoutMs: z.int().min(1000).max(45000).optional() }),
  handler: async ({ sessionIds, timeoutMs = 30_000 }, { sessionId, sessions }) => ({ sessions: await sessions.waitSessions(sessionId, sessionIds, timeoutMs) }),
});

export const sessionSend = defineTool({
  name: 'session_send',
  description:
    'Sends a message to a reachable session, which starts working on it; only when the person asks. It runs with the lower of that session\'s permission and this one\'s. ' +
    'A session that waits for an approval refuses it, and so does one that is working, unless this session is a voice call: then the message goes into the turn that runs, without stopping it. When it is refused, tell the person. Read its answer later with session_read.',
  access: 'actsAsSession',
  delegation: true,
  input: z.strictObject({ sessionId: name, message: z.string().min(1).max(chatCaps.message), requestId }),
  handler: ({ sessionId: target, ...args }, { sessionId, sessions }) => sessions.sendToSession(sessionId, target, args),
});

export const sessionStop = defineTool({
  name: 'session_stop',
  description: 'Stops what a reachable session is doing now; its conversation stays as it is. Only when the person asks.',
  access: 'actsAsSession',
  delegation: true,
  input: z.strictObject({ sessionId: name }),
  handler: ({ sessionId: target }, { sessionId, sessions }) => sessions.stopSession(sessionId, target),
});
