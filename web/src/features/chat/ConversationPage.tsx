import { useEffect, useMemo, useState, useSyncExternalStore } from 'react';
import type { PlanRequest } from '../../connection/protocol.ts';
import { agentMatches, commandMatches, putWord, sessionMatches, tokenFor, wordAt, type SendAction } from '../../core/message/composing.ts';
import { activityOf } from '../../core/chat/conversation.ts';
import type { Catalog } from '../../core/host/catalog.ts';
import type { Conversations, OpenConversation } from '../../core/chat/conversations.ts';
import { contextUse } from '../../core/chat/feed/around.ts';
import { feedRows } from '../../core/chat/feed/feed.ts';
import { preparations } from '../../core/chat/feed/preparations.ts';
import type { FeedRow } from '../../core/chat/feed/rows.ts';
import type { HostConnection } from '../../core/host/host.ts';
import type { SessionsStore } from '../../core/sessions/sessions.ts';
import { FilesPanel } from './FilesPanel.tsx';

// With no design yet: it shows what the core gives and calls what it offers, to see them work.

type Props = {
  host: HostConnection;
  all: Conversations;
  sessions: SessionsStore;
  catalog: Catalog;
  sessionId: string;
  /** The first message, until the host records it. */
  message?: string;
  typedSince?: string;
  cancelled(plan: PlanRequest): void;
  open(sessionId: string): void;
};

export function ConversationPage(props: Props) {
  const { all, sessionId, typedSince } = props;
  const [shown, setShown] = useState<OpenConversation>();
  useEffect(() => {
    const opened = all.show(sessionId);
    if (typedSince && opened.box.state().text === '') opened.box.setText(typedSince);
    setShown(opened);
    return () => all.hide(sessionId);
  }, [all, sessionId, typedSince]);
  return shown ? <Conversation {...props} {...shown} /> : null;
}

const wordsOf = (row: FeedRow): string => {
  if (row.row === 'user') return row.event.text;
  if (row.row === 'agent') return row.text;
  if (row.row === 'tools') {
    const calls = row.calls.map((call) => `${call.tool} ${call.arg} (${call.status})`);
    return [...row.thoughts.map(({ text }) => text), ...calls, ...row.subagents.map((one) => `${one.title} (${one.status}, ${one.steps})`)].join('\n');
  }
  if (row.row === 'approval') return `${row.event.tool} ${row.event.arg ?? ''} (${row.state})`;
  if (row.row === 'turnEnd') return JSON.stringify(row.summary);
  if (row.row === 'handedOver') return `${row.agent ?? ''} ${row.task ?? ''} (${row.status})`;
  if (row.row === 'handedBack') return `${row.event.title}: ${row.event.answer} (${row.reading ?? ''})`;
  return 'event' in row && 'text' in row.event ? row.event.text : '';
};
const actionWords: Record<SendAction, string> = { send: 'Send', steer: 'Steer', queue: 'Queue', interrupt: 'Interrupt and send', stop: 'Stop' };

function Conversation({ host, sessions, catalog, sessionId, message, cancelled, open, conversation, box }: Props & OpenConversation) {
  const state = useSyncExternalStore(conversation.subscribe, conversation.state);
  const written = useSyncExternalStore(box.subscribe, box.state);
  const { sessions: listed } = useSyncExternalStore(sessions.subscribe, sessions.state);
  const { offers } = useSyncExternalStore(catalog.subscribe, catalog.state);
  const [cursor, setCursor] = useState(0);
  const [refused, setRefused] = useState('');
  const { session, events, streaming, approvals } = state;
  const activity = activityOf(session);
  const rows = useMemo(
    () => feedRows(events, { streaming, waiting: approvals.map(({ approvalId }) => approvalId), working: activity !== 'idle' }),
    [events, streaming, approvals, activity],
  );
  const steps = useMemo(() => preparations(events, { preparation: session?.preparation ?? null, complete: state.hasOlder === false }), [events, session?.preparation, state.hasOlder]);

  const run = (action: Promise<unknown>) => {
    setRefused('');
    action.catch((error: Error) => setRefused(error.message));
  };
  const command = wordAt(written.text, cursor, '/');
  const mention = wordAt(written.text, cursor, '@');
  const mentioned = [
    ...(mention ? agentMatches(offers?.agents ?? [], mention.query) : []).map(({ name }) => ({ kind: 'agent' as const, agent: name, token: tokenFor(name, name, written.references) })),
    ...(mention ? sessionMatches(listed, mention.query, { current: sessionId, folder: session?.folder }) : []).map(({ id, title }) => ({ kind: 'session' as const, sessionId: id, token: tokenFor(title ?? 'Untitled', id, written.references) })),
  ];
  const context = contextUse(rows);
  const problems = [refused, written.problem?.message, written.optionProblem?.message, state.refused?.message].filter((one) => one);
  const action = box.action();

  return (
    <section>
      <h1>{session?.title ?? 'Untitled'}</h1>
      <p role="status">{state.gone ? 'This session was deleted.' : state.loaded ? activity : 'Loading…'}</p>
      {context && <p>Context: {context.tokens} of {context.window ?? '?'}</p>}
      {state.hasOlder && <button disabled={state.readingOlder} onClick={() => void conversation.loadOlder()}>Older</button>}
      {steps.map((one) => (
        <p key={one.id}>{one.kind}: {one.steps.map((step) => `${step.step} ${step.status} ${step.detail ?? ''}`).join(', ')}</p>
      ))}
      {message && events.some((event) => event.kind === 'user') === false && <p>user: {message}</p>}
      <ol>
        {rows.map((row) => (
          <li key={row.id}>
            {row.row}: <span style={{ whiteSpace: 'pre-wrap' }}>{wordsOf(row)}</span>
            {row.row === 'agent' && row.writing === false && <button onClick={() => box.setQuote(row.text)}>Quote</button>}
            {row.row === 'agent' && row.forkAt !== undefined && <button onClick={() => run(conversation.fork(row.forkAt!).then(({ session: made }) => open(made.id)))}>Fork</button>}
          </li>
        ))}
      </ol>
      {written.sending && <p>Sending: {written.sending}</p>}
      {state.progress && <p>{String(state.progress)}</p>}
      {session?.preparation === 'failed' && <button onClick={() => run(conversation.retryPreparation())}>Try again</button>}
      {session?.preparation === 'running' && <button onClick={() => run(conversation.cancelPreparation().then((plan) => plan && cancelled(plan)))}>Cancel</button>}
      {approvals.map((approval) => (
        <p key={approval.approvalId}>
          {approval.tool} {approval.arg}{' '}
          {approval.choices.map((choice) => (
            <button key={choice.id} onClick={() => run(conversation.answer(approval.approvalId, choice.id))}>{choice.label}</button>
          ))}
        </p>
      ))}
      {written.queued && (
        <p>
          Waiting: {written.queued} <button onClick={() => void box.sendQueuedNow()}>Send now</button> <button onClick={box.editQueued}>Edit</button> <button onClick={box.dropQueued}>Drop</button>
        </p>
      )}
      {problems.map((words) => <p role="alert" key={words}>{words}</p>)}
      <form
        onSubmit={(event) => {
          event.preventDefault();
          run(action === 'stop' ? conversation.stopAll() : box.submit());
        }}
      >
        {written.quote && <p>Quoting: {written.quote} <button type="button" onClick={() => box.setQuote(undefined)}>Remove</button></p>}
        <textarea
          aria-label="Message"
          value={written.text}
          onChange={(event) => {
            box.setText(event.target.value);
            setCursor(event.target.selectionStart);
          }}
        />
        {command && commandMatches(box.commands(), command.query).slice(0, 8).map(({ id, name }) => (
          <button type="button" key={id} onClick={() => box.setText(putWord(written.text, command, `/${name}`).text)}>/{name}</button>
        ))}
        {mention && mentioned.slice(0, 8).map((reference) => (
          <button
            type="button"
            key={reference.token}
            onClick={() => {
              box.pick(reference);
              box.setText(putWord(written.text, mention, reference.token).text);
            }}
          >
            {reference.token}
          </button>
        ))}
        <input type="file" multiple aria-label="Files" onChange={(event) => box.files.attach([...(event.target.files ?? [])].map(localFile))} />
        {written.files.map((file) => (
          <span key={file.id}>{file.name} {file.problem?.message} <button type="button" onClick={() => box.files.remove(file.id)}>Remove</button></span>
        ))}
        <label>
          Agent{' '}
          <select value={written.agent ?? session?.agent ?? ''} onChange={(event) => box.chooseAgent(event.target.value)}>
            {(offers?.agents ?? []).filter(({ found }) => found).map(({ name }) => <option key={name}>{name}</option>)}
          </select>
        </label>
        {box.options().map((option) => (
          <label key={option.id}>
            {option.label}{' '}
            <select value={option.current} onChange={(event) => run(box.chooseOption(option.id, event.target.value))}>
              {option.values.map(({ id, label }) => <option key={id} value={id}>{label}</option>)}
            </select>
          </label>
        ))}
        <button>{actionWords[action]}</button>
        {activity === 'working' && <button type="button" onClick={() => run(box.escape())}>Stop the turn</button>}
      </form>
      <FilesPanel host={host} sessionId={sessionId} />
    </section>
  );
}

const localFile = (file: File) => ({ name: file.name, size: file.size, read: async (from: number, to: number) => new Uint8Array(await file.slice(from, to).arrayBuffer()) });
