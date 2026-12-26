import { useEffect, useState, useSyncExternalStore } from 'react';
import type { ConversationStore } from '../../core/chat/conversation.ts';
import { activityOf } from '../../core/sessions/activity.ts';
import type { MessageBox } from '../../core/chat/message-box.ts';
import type { Catalog } from '../../core/host/catalog.ts';
import type { AsideMessages } from '../../core/message/aside.ts';
import { agentMatches, commandMatches, putWord, sessionMatches, tokenFor, wordAt, type SendAction, type WhileWorking } from '../../core/message/composing.ts';
import type { ListedSession } from '../../core/sessions/sessions.ts';
import { accountUsage } from '../../core/usage/quotas.ts';
import type { UsageStore } from '../../core/usage/usage.ts';
import { pickedFiles } from '../attach.ts';
import { AsideList } from '../message/AsideList.tsx';
import { MessageField } from '../message/MessageField.tsx';

const actionWords: Record<SendAction, string> = { send: 'Send', steer: 'Steer', queue: 'Queue', interrupt: 'Interrupt and send', stop: 'Stop' };
type Props = { box: MessageBox; conversation: ConversationStore; sessionId: string; catalog: Catalog; sessions: ListedSession[]; whileWorking: WhileWorking; aside: AsideMessages; usage: UsageStore; run(action: Promise<unknown>): void };

/** Where the next message of a session is written, with its agent and options. */
export function MessageForm({ box, conversation, sessionId, catalog, sessions: listed, whileWorking, aside, usage, run }: Props) {
  const written = useSyncExternalStore(box.subscribe, box.state);
  const { session } = useSyncExternalStore(conversation.subscribe, conversation.state);
  const { offers } = useSyncExternalStore(catalog.subscribe, catalog.state);
  const [cursor, setCursor] = useState(0);
  const { quotas } = useSyncExternalStore(usage.subscribe, usage.state);
  const activity = activityOf(session);
  useEffect(() => void usage.readUnlessRecent(), [usage, activity]); // a turn that ended used some
  const limits = session && accountUsage(quotas, session.agent);
  const action = box.action(whileWorking);
  const command = wordAt(written.text, cursor, '/');
  const mention = wordAt(written.text, cursor, '@');
  const mentioned = [
    ...(mention ? agentMatches(offers?.agents ?? [], mention.query) : []).map(({ name }) => ({ kind: 'agent' as const, agent: name, token: tokenFor(name, name, written.references) })),
    ...(mention ? sessionMatches(listed, mention.query, { current: sessionId, folder: session?.folder }) : []).map(({ id, title }) => ({
      kind: 'session' as const,
      sessionId: id,
      token: tokenFor(title ?? 'Untitled', id, written.references),
    })),
  ];
  return (
    <form
      onSubmit={(event) => {
        event.preventDefault();
        run(action === 'stop' ? conversation.stopAll() : box.submit(whileWorking));
      }}
    >
      {written.quote && <p>Quoting: {written.quote} <button type="button" onClick={() => box.setQuote(undefined)}>Remove</button></p>}
      <MessageField label="Message" text={written.text} setText={box.setText} walk={box.walk} moved={setCursor} />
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
      <input type="file" multiple aria-label="Files" onChange={(event) => box.files.attach(pickedFiles(event))} />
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
      <AsideList aside={aside} box={box} empty={written.text.trim() === '' && written.files.length === 0} origin={session?.title ?? 'Untitled'} />
      {limits?.meters.map(({ kind, meter }) => <span key={kind}>{kind}: {Math.round((meter.solid + meter.refilling) * 100)}% used </span>)}
      <button>{actionWords[action]}</button>
      {activity === 'working' && <button type="button" onClick={() => run(box.escape())}>Stop the turn</button>}
    </form>
  );
}
