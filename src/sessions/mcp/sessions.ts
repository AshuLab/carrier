import { z } from 'zod';
import { defineTool } from '../mcp.ts';
import { chatCaps } from '../transcript.ts';

// The other sessions of the person. Their list is open to a session with no parent; one is read, written to or stopped only when the person named it
// or this session created it (ADR 0089), and create, write and stop only in a turn that a message of the person started (ADR 0090).

const name = z.string().min(1).max(100);
const requestId = z.string().min(1).max(64).optional();

export const sessionsList = defineTool({
  name: 'sessions',
  description:
    'Lists the person\'s other sessions, the most recently active first, each with its id, title, repository, agent, state (idle, working, waiting_approval or preparing) and reachable. ' +
    'You can read (session_read), write to (session_send) and stop (session_stop) only a reachable one: one the person named with @ in this conversation, or one you created. ' +
    'To reach another, ask the person to name it with @.',
  access: 'readsAsSession',
  input: z.strictObject({}),
  handler: (_args, { sessionId, sessions }) => ({ sessions: sessions.listSessions(sessionId) }),
});

export const sessionCreate = defineTool({
  name: 'session_create',
  description:
    'Creates a new session the person sees in their list and can go on with, in this repository and its own worktree, with the task as its first message, and answers its id at once. ' +
    'Only when the person asks for a new session; to hand a task to another agent and wait for its answer, use delegate_start. ' +
    'It runs this session\'s agent unless agent names another, never with more permission than this session. Pass model and effort only when the person asked for them. ' +
    'You are not told when it finishes: the person sees a notice here. At most four created sessions can be working at once.',
  access: 'actsAsSession',
  delegation: true,
  input: z.strictObject({ task: z.string().min(1).max(chatCaps.message), agent: name.optional(), model: name.optional(), effort: name.optional(), requestId }),
  handler: (args, { sessionId, sessions }) => sessions.createSession(sessionId, args),
});

export const sessionSend = defineTool({
  name: 'session_send',
  description:
    'Sends a message to a reachable session, which starts working on it; only when the person asks. It runs with the lower of that session\'s permission and this one\'s. ' +
    'A session that is working or waits for an approval refuses it: tell the person. Read its answer later with session_read.',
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
