import { useEffect, useMemo, useState, useSyncExternalStore } from 'react';
import type { PlanRequest, TranscriptEvent } from '../../connection/protocol.ts';
import { activityOf, conversationStore } from '../../core/conversation.ts';
import type { HostConnection } from '../../core/host.ts';

// With no design yet: it shows what the core gives and calls what it offers, to see them work.

const lineOf = (event: TranscriptEvent): string => {
  if (event.kind === 'step') return `${event.step} ${event.status} ${event.detail ?? ''}`;
  if (event.kind === 'tool_start' || event.kind === 'tool_end') return `${event.tool} ${event.arg ?? ''} ${event.status ?? ''}`;
  return 'text' in event ? (event.text ?? '') : '';
};

type Props = { host: HostConnection; sessionId: string; /** The first message, until the host records it. */ message?: string; typedSince?: string; cancelled(plan: PlanRequest): void };

export function ConversationPage({ host, sessionId, message, typedSince = '', cancelled }: Props) {
  const conversation = useMemo(() => conversationStore(host, sessionId), [host, sessionId]);
  const state = useSyncExternalStore(conversation.subscribe, conversation.state);
  const [text, setText] = useState(typedSince);
  const [problem, setProblem] = useState('');
  useEffect(() => {
    conversation.start();
    return conversation.stop;
  }, [conversation]);

  const run = (action: Promise<unknown>) => {
    setProblem('');
    action.catch((error: Error) => setProblem(error.message));
  };

  return (
    <section>
      <h1>{state.session?.title ?? 'Untitled'}</h1>
      <p role="status">{state.gone ? 'This session was deleted.' : state.loaded ? activityOf(state.session) : 'Loading…'}</p>
      {state.hasOlder && <button disabled={state.readingOlder} onClick={() => void conversation.loadOlder()}>Older</button>}
      {message && state.events.some((event) => event.kind === 'user') === false && <p>user: {message}</p>}
      <ol>
        {state.events.map((event) => (
          <li key={event.id}>{event.kind}: {lineOf(event)}</li>
        ))}
      </ol>
      {state.progress && <p>{String(state.progress)}</p>}
      {state.session?.preparation === 'failed' && <button onClick={() => run(conversation.retryPreparation())}>Try again</button>}
      {state.session?.preparation === 'running' && (
        <button onClick={() => run(conversation.cancelPreparation().then((plan) => plan && cancelled(plan)))}>Cancel</button>
      )}
      {state.streaming && <p>{state.streaming}</p>}
      {state.approvals.map((approval) => (
        <p key={approval.approvalId}>
          {approval.tool} {approval.arg}{' '}
          {approval.choices.map((choice) => (
            <button key={choice.id} onClick={() => run(conversation.answer(approval.approvalId, choice.id))}>{choice.label}</button>
          ))}
        </p>
      ))}
      {(problem || state.refused) && <p role="alert">{problem || state.refused?.message}</p>}
      <form
        onSubmit={(event) => {
          event.preventDefault();
          run(conversation.send(text).then(() => setText('')));
        }}
      >
        <input aria-label="Message" value={text} onChange={(event) => setText(event.target.value)} />
        <button disabled={text.trim() === ''}>Send</button>
        <button type="button" onClick={() => run(conversation.interrupt())}>Stop</button>
      </form>
    </section>
  );
}
