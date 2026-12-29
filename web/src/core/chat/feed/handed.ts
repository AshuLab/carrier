import type { TranscriptEvent } from '../../../../../src/client/connection/protocol.ts';
import type { ListedSession } from '../../../../../src/client/sessions/sessions.ts';
import type { HandedOver, Of, Reading } from './rows.ts';

// What a session hands to others (sessions it creates, runs it starts) and what comes back.

const own = 'mcp__carrier-sessions__';
export const waitTools = new Set([`${own}provider_run_wait`, `${own}session_wait`]);
/** Calls that only look at what was handed over: shown when they fail. */
export const quietTools = new Set([...waitTools, `${own}provider_run_list`, `${own}provider_run_stop`]);
export const handOverTools: Record<string, HandedOver['made']> = { [`${own}session_create`]: 'session', [`${own}provider_run_start`]: 'run' };
export const endNotices = new Set(['createdFinished', 'createdFailed', 'runFinished', 'runFailed'].map((what) => `session.notice.${what}`));

/** What became of each thing that came back, by the id of its event; one that asks for the person has none. */
export function readingsOf(events: TranscriptEvent[]): Map<number, Reading> {
  type Back = Of<'handback'>;
  const readings = new Map<number, Reading>();
  const answering = new Map<string, Back>();
  const unread = new Map<string, Back>();
  let holding: { back: Back; calls: Set<string> }[] = [];
  let waits = new Set<string>();
  const say = (back: Back, reading: Reading) => void readings.set(back.id, reading);

  for (const event of events) {
    if ('parentCallId' in event && event.parentCallId !== undefined) continue;
    if (event.kind === 'tool_start' && waitTools.has(event.tool)) waits.add(event.callId);
    else if (event.kind === 'tool_end' && waits.delete(event.callId)) {
      for (const { back, calls } of holding) if (calls.delete(event.callId) && calls.size === 0) say(back, 'read');
      holding = holding.filter(({ calls }) => calls.size > 0);
    } else if (event.kind === 'turn_end') {
      waits = new Set();
      for (const { back } of holding) {
        answering.set(back.session, back);
        say(back, 'pending');
      }
      holding = [];
    } else if (event.kind === 'user' && event.from === undefined) {
      for (const [session, back] of unread) {
        if (event.text.trim().endsWith(`\n\n${back.answer.trim()}`) === false) continue;
        say(back, 'sent');
        unread.delete(session);
      }
    } else if (event.kind === 'handback' && event.outcome !== 'needs_you') {
      answering.set(event.session, event);
      say(event, 'pending');
    } else if (event.kind === 'wake' || (event.kind === 'notice' && endNotices.has(event.code ?? ''))) {
      const back = answering.get(event.session ?? '');
      if (back === undefined) continue;
      answering.delete(back.session);
      if (event.kind === 'wake') say(back, 'read');
      else if (event.waited === true && waits.size > 0) {
        holding.push({ back, calls: new Set(waits) });
        say(back, 'waiting');
      } else if (event.waited === true) say(back, 'read');
      else if (back.answer === '') readings.delete(back.id);
      else {
        unread.set(back.session, back);
        say(back, 'unread');
      }
    }
  }
  return readings;
}

/** The message that gives the agent an answer it was never told: what it is, in the page's words, and the answer. It is known as sent by its end. */
export const answerMessage = (words: string, { answer }: Pick<Of<'handback'>, 'answer'>) => `${words}\n\n${answer}`;

export type HandedOut = { id: string; agent: string; title: string | null; /** The other host it is on. */ on?: { serverId: string; name: string }; state: 'needsYou' | 'working' | 'failed' | 'interrupted' | 'done' };
function handed({ id, agent, title, state, lastOutcome, preparation = null }: Pick<ListedSession, 'id' | 'agent' | 'title' | 'state'> & { lastOutcome: string | null; preparation?: ListedSession['preparation'] }): HandedOut {
  const ended = lastOutcome === 'error' ? 'failed' : lastOutcome === 'interrupted' ? 'interrupted' : 'done';
  const now = state === 'waiting_approval' ? 'needsYou' : state === 'idle' ? ended : 'working';
  return { id, agent, title, state: preparation === 'failed' ? 'failed' : preparation === 'running' ? 'working' : now };
}

/** A session of another host, as its own list says it; none when this client does not have it. */
export type SessionThere = (serverId: string, sessionId: string) => ListedSession | undefined;
/**
 * What a session handed to others and how each goes: the runs it started and the sessions it created, oldest first, those on other hosts last.
 * One of those that this client cannot read shows only while its answer is waited for, so it is sure to go.
 */
export function handedOut(sessionId: string, sessions: ListedSession[], there: SessionThere = () => undefined) {
  const creator = sessions.find(({ id }) => id === sessionId);
  const away = (creator?.createdElsewhere ?? []).flatMap(({ serverId, host: name, sessionId: id, title, awaited }): HandedOut[] => {
    const found = there(serverId, id);
    const on = { serverId, name };
    if (found) return [{ ...handed(found), on }];
    return awaited ? [{ id, agent: '', title, state: 'working', on }] : [];
  });
  return {
    runs: (creator?.children ?? []).map(handed),
    created: [...sessions.filter(({ createdBySessionId }) => createdBySessionId === sessionId).sort((a, b) => a.createdAt - b.createdAt).map(handed), ...away],
  };
}
