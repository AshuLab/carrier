import type { ListedSession } from '../sessions/sessions.ts';
import type { TranscriptEvent } from '../../connection/protocol.ts';
import { store } from '../base/store.ts';
import { endedProcesses, type EndedProcess } from './feed/around.ts';
import { handedOut, type HandedOut } from './feed/handed.ts';
import { launchedSubagents } from './feed/launched.ts';
import type { Subagent } from './feed/rows.ts';

type Process = ListedSession['background'][number];
export type BackgroundWork = {
  subagents: { running: Subagent[]; finished: Subagent[] };
  processes: { running: Process[]; ended: EndedProcess[] };
  /** The runs it started and the sessions it created; what became of them is the host's to say, so nothing of them is stopped or cleared here. */
  runs: HandedOut[];
  created: HandedOut[];
};
type Read = { sessionId: string; events: TranscriptEvent[]; working: boolean; background: Process[]; sessions: ListedSession[]; cleared: string[]; /** The task of the subagent that is looked at; none is the main agent. */ scope?: string };

/** What a conversation left going beside its turn, with what ended last first. */
export function backgroundWork({ sessionId, events, working, background, sessions, cleared, scope }: Read): BackgroundWork {
  const launched = launchedSubagents(events, working);
  const tasks = new Set([...launched.values()].map(({ subagent }) => subagent.taskId));
  const ownerOf = (task: string | undefined) => (task !== undefined && tasks.has(task) ? task : undefined);
  const mine = [...launched.values()].filter(({ parent }) => (parent === undefined ? undefined : launched.get(parent)?.subagent.taskId) === scope).map(({ subagent }) => subagent);
  const running = background.filter(({ agentWork, parentTaskId }) => agentWork === false && ownerOf(parentTaskId) === scope);
  const isOver = (id: string) => cleared.includes(id) === false;
  return {
    subagents: {
      running: mine.filter(({ status }) => status === 'running').sort((a, b) => a.startedAt - b.startedAt),
      finished: mine.filter(({ status, id }) => status !== 'running' && isOver(id)).sort((a, b) => (b.endedAt ?? b.startedAt) - (a.endedAt ?? a.startedAt)),
    },
    processes: { running, ended: endedProcesses(events).filter(({ taskId, parentTaskId }) => ownerOf(parentTaskId) === scope && isOver(taskId) && running.every(({ id }) => id !== taskId)) },
    ...handedOut(sessionId, sessions),
  };
}

/** What the person cleared from the lists of a conversation, for as long as it is open. */
export function clearedWork() {
  const { state, set, subscribe } = store<{ cleared: string[] }>({ cleared: [] });
  const clear = (ids: string[]) => set({ cleared: [...state().cleared, ...ids] });
  return { state, subscribe, clearSubagents: ({ subagents }: BackgroundWork) => clear(subagents.finished.map(({ id }) => id)), clearProcesses: ({ processes }: BackgroundWork) => clear(processes.ended.map(({ taskId }) => taskId)) };
}
export type ClearedWork = ReturnType<typeof clearedWork>;
