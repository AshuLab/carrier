import { useMemo, useState, useSyncExternalStore } from 'react';
import { backgroundWork, type ClearedWork } from '../../core/chat/background.ts';
import type { ConversationState, ConversationStore } from '../../core/chat/conversation.ts';
import type { HandedOut } from '../../core/chat/feed/handed.ts';
import { subagentWork } from '../../core/chat/feed/launched.ts';
import type { ListedSession } from '../../core/sessions/sessions.ts';

type Props = { sessionId: string; state: ConversationState; working: boolean; sessions: ListedSession[]; conversation: ConversationStore; cleared: ClearedWork; run(action: Promise<unknown>): void; open(sessionId: string): void };

/** With no design yet: the subagents, the processes, the runs and the sessions a conversation left going, and the work of one subagent. */
export function BackgroundPanel({ sessionId, state: { events, session }, working, sessions, conversation, cleared, run, open }: Props) {
  const { cleared: gone } = useSyncExternalStore(cleared.subscribe, cleared.state);
  const [callId, setCallId] = useState<string>();
  const looked = useMemo(() => (callId === undefined ? undefined : subagentWork(events, callId, working)), [events, callId, working]);
  const scope = looked?.subagent.taskId;
  const background = session?.background;
  const work = useMemo(() => backgroundWork({ sessionId, events, working, background: background ?? [], sessions, cleared: gone, scope }), [sessionId, events, working, background, sessions, gone, scope]);
  const { subagents, processes, runs, created } = work;
  const stop = (tasks: string[]) => run(Promise.all(tasks.map((taskId) => conversation.stopTask(taskId))));
  return (
    <details>
      <summary>Background: {subagents.running.length + processes.running.length} running</summary>
      {looked && (
        <>
          <h2>{looked.subagent.title || looked.subagent.type} · {looked.subagent.status}</h2>
          <button onClick={() => setCallId(undefined)}>Back</button>
          <p>{looked.brief}</p>
          <ol>{looked.rows.map((row) => <li key={row.id}>{row.row}</li>)}</ol>
          <p>{looked.subagent.report}</p>
        </>
      )}
      <ul>
        {[...subagents.running, ...subagents.finished].map(({ id, title, type, status, steps, taskId }) => (
          <li key={id}>
            <button onClick={() => setCallId(id)}>{title || type}</button> {status}, {steps} steps {status === 'running' && <button onClick={() => stop([taskId])}>Stop</button>}
          </li>
        ))}
        {processes.running.map(({ id, description }) => <li key={id}>{description} <button onClick={() => stop([id])}>Stop</button></li>)}
        {processes.ended.map(({ taskId, text, state }) => <li key={taskId}>{text}: {state}</li>)}
        {[...runs, ...created].map((one: HandedOut) => <li key={one.id}><button onClick={() => open(one.id)}>{one.title ?? one.agent}</button> {one.state}</li>)}
      </ul>
      {subagents.running.length > 1 && <button onClick={() => stop(subagents.running.map(({ taskId }) => taskId))}>Stop the subagents</button>}
      {processes.running.length > 1 && <button onClick={() => stop(processes.running.map(({ id }) => id))}>Stop the processes</button>}
      {subagents.finished.length > 0 && <button onClick={() => cleared.clearSubagents(work)}>Clear the subagents</button>}
      {processes.ended.length > 0 && <button onClick={() => cleared.clearProcesses(work)}>Clear the processes</button>}
    </details>
  );
}
