import { useEffect, useMemo, useState, useSyncExternalStore } from 'react';
import type { PlanRequest } from '../../connection/protocol.ts';
import { quoteOf, type WhileWorking } from '../../core/message/composing.ts';
import { activityOf } from '../../core/sessions/activity.ts';
import type { HostConnection } from '../../core/host/host.ts';
import type { Catalog } from '../../core/host/catalog.ts';
import type { Conversations, OpenConversation } from '../../core/chat/conversations.ts';
import { contextUse } from '../../core/chat/feed/around.ts';
import { feedRows } from '../../core/chat/feed/feed.ts';
import { preparations } from '../../core/chat/feed/preparations.ts';
import { answerMessage } from '../../core/chat/feed/handed.ts';
import type { FeedRow, Of } from '../../core/chat/feed/rows.ts';
import type { LinkAction } from '../../core/files/links.ts';
import type { UsageStore } from '../../core/usage/usage.ts';
import type { AsideMessages } from '../../core/message/aside.ts';
import type { SessionsStore } from '../../core/sessions/sessions.ts';
import { FilesPanel } from '../files/FilesPanel.tsx';
import { SentMessage } from '../message/SentMessage.tsx';
import { ApprovalForm } from './ApprovalForm.tsx';
import { BackgroundPanel } from './BackgroundPanel.tsx';
import { MessageForm } from './MessageForm.tsx';
import { NamedFiles } from './NamedFiles.tsx';

// With no design yet: it shows what the core gives and calls what it offers, to see them work.

type Props = {
  host: HostConnection;
  /** Its name, when it is not this machine. */
  otherHost?: string;
  all: Conversations;
  sessions: SessionsStore;
  catalog: Catalog;
  sessionId: string;
  /** The first message, until the host records it. */
  message?: string;
  typedSince?: string;
  whileWorking: WhileWorking;
  aside: AsideMessages;
  usage: UsageStore;
  /** Opens a file of this machine in its program, or shows it in its folder; absent for a session of another. */
  openHere?(action: Extract<LinkAction, { do: 'open' | 'show' }>): Promise<unknown>;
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

function Conversation({ host, otherHost, sessions, catalog, sessionId, message, whileWorking, cancelled, open, conversation, box, cleared, files, links, aside, usage, openHere }: Props & OpenConversation) {
  const state = useSyncExternalStore(conversation.subscribe, conversation.state);
  const written = useSyncExternalStore(box.subscribe, box.state);
  const { sessions: listed } = useSyncExternalStore(sessions.subscribe, sessions.state);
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
  const context = contextUse(rows);
  const problems = [refused, written.problem?.message, written.optionProblem?.message, state.refused?.message].filter((one) => one);

  return (
    <section>
      <h1>{session?.title ?? 'Untitled'}</h1>
      <p role="status">{state.gone ? 'This session was deleted.' : state.loaded ? activity : 'Loading…'}</p>
      {context && <p>Context: {context.tokens} of {context.window ?? '?'}</p>}
      {state.hasOlder && <button disabled={state.readingOlder} onClick={() => void conversation.loadOlder()}>Older</button>}
      {steps.map((one) => (
        <p key={one.id}>{one.kind}: {one.steps.map((step) => `${step.step} ${step.status} ${step.detail ?? ''}`).join(', ')}</p>
      ))}
      {message && events.some((event) => event.kind === 'user') === false && <p>user: <SentMessage host={host} message={message} /></p>}
      <ol>
        {rows.map((row) => (
          <li key={row.id}>
            {row.row}: <span style={{ whiteSpace: 'pre-wrap' }}>{row.row === 'user' ? <SentMessage host={host} message={row.event.text} /> : wordsOf(row)}</span>
            {row.row === 'agent' && row.writing === false && <NamedFiles text={row.text} links={links} files={files} folder={openHere && session?.folder} openHere={(action) => openHere && run(openHere(action))} />}
            {row.row === 'agent' && row.writing === false && <button onClick={() => box.setQuote(quoteOf(row.text))}>Quote</button>}
            {row.row === 'handedBack' && row.reading === 'unread' && <button disabled={activity !== 'idle'} onClick={() => run(conversation.send(answerMessage(answeredWords(row.event), row.event)))}>Read it in this chat</button>}
            {row.row === 'agent' && row.forkAt !== undefined && <button onClick={() => run(conversation.fork(row.forkAt!).then(({ session: made }) => open(made.id)))}>Fork</button>}
          </li>
        ))}
      </ol>
      {written.sending && <p>Sending: <SentMessage host={host} message={written.sending} /></p>}
      {state.progress && <p>{String(state.progress)}</p>}
      {session?.preparation === 'failed' && <button onClick={() => run(conversation.retryPreparation())}>Try again</button>}
      {session?.preparation === 'running' && <button onClick={() => run(conversation.cancelPreparation().then((plan) => plan && cancelled(plan)))}>Cancel</button>}
      {approvals.map((approval) => <ApprovalForm key={approval.approvalId} approval={approval} answer={(choiceId, answers) => run(conversation.answer(approval.approvalId, choiceId, answers))} />)}
      {written.queued && (
        <p>
          Waiting: <SentMessage host={host} message={written.queued} /> <button onClick={() => void box.sendQueuedNow()}>Send now</button> <button onClick={box.editQueued}>Edit</button> <button onClick={box.dropQueued}>Drop</button>
        </p>
      )}
      {problems.map((words) => <p role="alert" key={words}>{words}</p>)}
      {box.takesMessages() && <MessageForm box={box} conversation={conversation} sessionId={sessionId} catalog={catalog} sessions={listed} whileWorking={whileWorking} aside={aside} usage={usage} otherHost={otherHost} run={run} />}
      <BackgroundPanel sessionId={sessionId} state={state} working={activity !== 'idle'} sessions={listed} conversation={conversation} cleared={cleared} run={run} open={open} />
      <FilesPanel explorer={files} mention={(name) => box.setText(`${box.state().text}${box.state().text === '' ? '' : ' '}${name} `)} />
    </section>
  );
}

const answeredWords = ({ title, outcome }: Of<'handback'>) => `"${title || 'Untitled'}", a session or run that this chat started, ${outcome === 'failed' ? 'failed' : 'answered'}:`;
