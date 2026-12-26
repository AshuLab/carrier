import type { Reference, TranscriptEvent } from '../../connection/protocol.ts';
import { Refused } from '../../connection/service.ts';
import { conversationStore, type ConversationStore } from '../chat/conversation.ts';
import * as copy from '../copy/copy.generated.ts';
import type { Catalog } from '../host/catalog.ts';
import type { HostConnection } from '../host/host.ts';
import { chooseAll } from '../message/agent-options.ts';
import { sessionMatches } from '../message/composing.ts';
import { activityOf } from '../sessions/activity.ts';
import type { ListedSession, SessionsStore } from '../sessions/sessions.ts';
import type { CallLanguage } from './words.ts';

// The session a call is held with, which reaches the others with the sessions MCP. How it behaves is told by the host (`CALL` in `src/sessions/instructions.ts`).

export type CallHost = { connection: HostConnection; sessions: SessionsStore; catalog: Catalog };
type Reached = Extract<Reference, { kind: 'session' }>;
/** The most sessions the host takes in a message. */
const MOST = 20;
const MINUTE = 60_000;

/** Who can take a call. Antigravity has no permission levels, so it cannot drive other sessions. */
export const callAgents = ({ offers }: ReturnType<Catalog['state']>) => (offers?.agents ?? []).filter(({ found, harness }) => found && harness !== 'agy');
/** The session of the last call. */
export const lastCall = ({ calls }: ReturnType<SessionsStore['state']>) => calls.toSorted((a, b) => b.lastActiveAt - a.lastActiveAt)[0];
/** A call goes on in the last one's session: the same agent, hung up a short while ago, and not so old that all it holds makes each answer slower and dearer. */
export const continuesCall = (last: Pick<ListedSession, 'agent' | 'lastActiveAt' | 'createdAt'>, agent: string, now: number) =>
  last.agent === agent && now - last.lastActiveAt < 30 * MINUTE && now - last.createdAt < 240 * MINUTE;

/** The sessions the call lets its agent read and write to: the person gives them by calling. */
export const reachable = ({ sessions }: ReturnType<SessionsStore['state']>): Reached[] =>
  sessionMatches(sessions, '').slice(0, MOST).map(({ id, title }) => ({ kind: 'session', sessionId: id, token: `@${(title || 'Untitled').replaceAll('\n', ' ').slice(0, 250)}` }));

/** What the agent said by itself after an event, whole. */
export const answersAfter = (events: TranscriptEvent[], after: number) =>
  events.flatMap((event) => (event.id > after && event.kind === 'assistant' && event.parentCallId === undefined ? [event.text] : []));

/** Why a turn failed after an event, empty when nobody said why. It is an error with its reason and then an end that says so: the end counts only with no error before it, so a failure is told once though the two are read apart. */
export function failureAfter(events: TranscriptEvent[], after: number): string | undefined {
  const main = events.filter((event) => ('parentCallId' in event && event.parentCallId !== undefined) === false);
  const error = main.find(({ id, kind }) => id > after && kind === 'error');
  if (error?.kind === 'error') return error.text;
  const at = main.findLastIndex(({ kind }) => kind === 'turn_end');
  const end = main[at];
  if (end?.kind !== 'turn_end' || end.id <= after || end.outcome !== 'error') return undefined;
  const turn = main.slice(main.slice(0, at).findLastIndex(({ kind }) => kind === 'turn_end') + 1, at);
  return turn.some(({ kind }) => kind === 'error') ? undefined : '';
}

/** Resolves when the conversation is as asked. */
const until = (conversation: ConversationStore, check: (state: ReturnType<ConversationStore['state']>) => boolean) =>
  new Promise<void>((resolve) => {
    if (check(conversation.state())) return resolve();
    const leave = conversation.subscribe(() => {
      if (check(conversation.state()) === false) return;
      leave();
      resolve();
    });
  });
const isIdle = ({ session }: ReturnType<ConversationStore['state']>) => ['idle', 'background'].includes(activityOf(session));

/** Sends what the person said: into the turn that is open, or as a message. One that the turn cannot take goes when it ends. */
export async function tell(conversation: ConversationStore, text: string, references: Reached[]): Promise<void> {
  try {
    await conversation.send(text, { steer: isIdle(conversation.state()) === false, references });
  } catch (error) {
    if (error instanceof Refused === false || error.code !== 'session.notSteerable') throw error;
    await until(conversation, isIdle);
    await tell(conversation, text, references);
  }
}

function opening(reach: Reached[], language: CallLanguage, { again, before }: { again?: boolean; before?: ListedSession }): string {
  return [
    `(Carrier: ${again ? 'the person calls again, a while after hanging up' : 'a call starts'}. Speak ${language === 'es' ? 'Spanish' : 'English'}. ${reach.length === 0 ? 'There are no other sessions.' : 'Their sessions, the most recent first; session_list says how each one is:'}`,
    ...reach.map(({ token, sessionId }) => `- "${token.slice(1)}" (id ${sessionId})`),
    ...(before ? [`The call before this one is the session with id ${before.id}: read it only if they speak of something from it.`] : []),
    ')\n\nGreet me in one short sentence, without using tools.',
  ].join('\n');
}

/** Opens the session of a call, or goes on in the last one's, and tells it that a call begins: its answer is the greeting. `seen` is the last event before that. */
export async function dial({ connection, sessions }: CallHost, { agent, harness, model: wanted, language }: { agent: string; harness: string; model: string; language: CallLanguage }) {
  const { options } = await connection.ask('agentOptions', { agent });
  const models = options.find(({ id }) => id === 'model')?.values.map(({ id }) => id) ?? [];
  const model = models.find((id) => id === wanted) ?? models.find((id) => /haiku|luna/.test(id)); // the saved one can be of another agent
  const last = lastCall(sessions.state());
  const reach = reachable(sessions.state());
  const open = async (sessionId: string) => {
    const conversation = conversationStore(connection, sessionId);
    conversation.start();
    await until(conversation, ({ loaded, gone }) => loaded || gone);
    return conversation;
  };
  if (last !== undefined && continuesCall(last, agent, Date.now())) {
    const conversation = await open(last.id);
    try {
      const seen = conversation.state().events.at(-1)?.id ?? 0;
      if (last.live === false) await conversation.resume();
      if (model !== undefined) await conversation.setOption('model', model);
      await tell(conversation, opening(reach, language, { again: true }), reach);
      return { sessionId: last.id, conversation, seen };
    } catch (error) {
      conversation.stop();
      throw error;
    }
  }
  const access: Record<string, string> = harness === 'codex' ? { sandbox: 'workspace-write', approvalPolicy: 'on-request' } : { permissionMode: 'auto' };
  const name = copy.callsOperator(language);
  // the last call has a place among them, for the agent to read when the person speaks of it
  const references = last === undefined ? reach : [...reach.slice(0, MOST - 1), { kind: 'session' as const, sessionId: last.id, token: `@${last.title || name}` }];
  const { session } = await connection.ask('open', {
    plan: {
      workspace: { kind: 'scratch' },
      agent,
      options: chooseAll(options, { ...access, effort: 'low', ...(model !== undefined && { model }) }),
      text: opening(reach, language, { before: last }),
      references,
      call: true,
    },
  });
  await connection.ask('rename', { sessionId: session.id, title: name }).catch(() => {}); // only its own page shows the name
  // one call is kept; the clock of the scratch sessions deletes the archived ones
  await Promise.allSettled(sessions.state().calls.filter(({ id }) => id !== session.id).map(({ id }) => connection.ask('archive', { sessionId: id, archived: true })));
  return { sessionId: session.id, conversation: await open(session.id), seen: 0 };
}
