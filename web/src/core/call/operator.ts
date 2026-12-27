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
import type { CallLanguage } from './language.ts';

// The session a call is held with, which reaches the others with the sessions MCP. How it behaves is told by the host (`CALL` in `src/sessions/instructions.ts`).

export type CallHost = { connection: HostConnection; sessions: SessionsStore; catalog: Catalog };
type Reached = Extract<Reference, { kind: 'session' }>;
/** The most sessions the host takes in a message. */
const MOST = 20;

/** Who can take a call. Antigravity has no permission levels, so it cannot drive other sessions. */
export const callAgents = ({ offers }: ReturnType<Catalog['state']>) => (offers?.agents ?? []).filter(({ found, harness }) => found && harness !== 'agy');
/** The session of the last call: the ones before are archived. */
export const lastCall = ({ calls }: ReturnType<SessionsStore['state']>) => calls.filter(({ archived }) => archived === false).toSorted((a, b) => b.lastActiveAt - a.lastActiveAt)[0];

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

function opening(reach: Reached[], language: CallLanguage, before?: ListedSession): string {
  return [
    `(Carrier: a call starts. Speak ${new Intl.DisplayNames('en', { type: 'language' }).of(language)}. ${reach.length === 0 ? 'There are no other sessions.' : 'Their sessions, the most recent first; session_list says how each one is:'}`,
    ...reach.map(({ token, sessionId }) => `- "${token.slice(1)}" (id ${sessionId})`),
    ...(before ? [`The call before this one is the session with id ${before.id}: read it only if they speak of something from it.`] : []),
    ')\n\nGreet me in one short sentence, without using tools.',
  ].join('\n');
}

/** Opens the session of a call, one for each (ADR 0115), and tells it that a call begins: its answer is the greeting. */
export async function dial({ connection, sessions }: CallHost, { agent, harness, model: wanted, language }: { agent: string; harness: string; model: string; language: CallLanguage }) {
  const { options } = await connection.ask('agentOptions', { agent });
  const models = options.find(({ id }) => id === 'model')?.values.map(({ id }) => id) ?? [];
  const model = models.find((id) => id === wanted) ?? models.find((id) => /haiku|luna/.test(id)); // the saved one can be of another agent
  const last = lastCall(sessions.state());
  const reach = reachable(sessions.state());
  const access: Record<string, string> = harness === 'codex' ? { sandbox: 'workspace-write', approvalPolicy: 'on-request' } : { permissionMode: 'auto' };
  const name = copy.callsOperator(language);
  // the last call has a place among them, for the agent to read when the person speaks of it
  const references = last === undefined ? reach : [...reach.slice(0, MOST - 1), { kind: 'session' as const, sessionId: last.id, token: `@${last.title || name}` }];
  const { session } = await connection.ask('open', {
    plan: {
      workspace: { kind: 'scratch' },
      agent,
      options: chooseAll(options, { ...access, effort: 'low', ...(model !== undefined && { model }) }),
      text: opening(reach, language, last),
      references,
      call: true,
    },
  });
  await connection.ask('rename', { sessionId: session.id, title: name }).catch(() => {}); // it is named by what the person says when it ends
  // the ones before are only read from here on; the clock deletes them (`callDeleteAfterDays`)
  await Promise.allSettled(sessions.state().calls.filter(({ id, archived }) => archived === false && id !== session.id).map(({ id }) => connection.ask('archive', { sessionId: id, archived: true })));
  const conversation = conversationStore(connection, session.id);
  conversation.start();
  await until(conversation, ({ loaded, gone }) => loaded || gone);
  return { sessionId: session.id, conversation };
}
