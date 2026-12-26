import { useSyncExternalStore } from 'react';
import type { SessionActions } from '../../core/sessions/actions.ts';
import { archiveNote, processesStopped } from '../../core/sessions/archive.ts';
import type { SessionRow } from '../../core/sessions/rows.ts';
import { pendingWork, snoozeOffers } from '../../core/sessions/snooze.ts';
import { lossWords } from './loss-words.ts';

type Props = { row: SessionRow; actions: SessionActions; looking: boolean; now: number; open(): void; gone(): void };

export function SessionItem({ row: { session, status, project, snoozed }, actions, looking, now, open, gone }: Props) {
  const { saving, problems } = useSyncExternalStore(actions.changes.subscribe, actions.changes.state);
  const { id } = session;
  const title = session.title ?? 'Untitled';
  const pending = pendingWork(session);
  const note = session.archived ? archiveNote(session, now) : undefined;
  const archive = () => {
    const processes = processesStopped(session).map(({ description }) => description);
    if (processes.length === 0 || confirm(`This stops ${processes.join(', ')}.`)) void actions.archive(id).then(() => actions.changes.state().problems[id] === undefined && gone());
  };
  const remove = async () => {
    const losses = await actions.losses([session]);
    if ((losses === undefined || confirm(lossWords(losses))) && (await actions.remove([id])).length > 0) gone();
  };
  const rename = () => {
    const next = prompt('Title', title);
    if (next !== null) void actions.rename(id, next);
  };
  return (
    <li>
      <button aria-current={looking} onClick={open}>{title}</button> {project} · {session.agent} · {status}
      {note && ('kept' in note ? ' · Kept: it has unsaved work' : ` · Deleted in ${note.deletedIn} days`)}
      <fieldset disabled={saving.includes(id)}>
        {session.archived ? (
          <button onClick={() => void actions.restore(id)}>Restore</button>
        ) : (
          <>
            <button onClick={() => void actions.pin(id, session.pinned === false)}>{session.pinned ? 'Unpin' : 'Pin'}</button>
            {snoozed ? <button onClick={() => void actions.snooze(id, null)}>Bring back</button> : snoozeOffers(now).map(({ option, until }) => <button key={option} disabled={pending !== undefined} onClick={() => void actions.snooze(id, until)}>{option}</button>)}
            <button disabled={looking} onClick={() => void (status === 'unread' ? actions.markRead(session) : actions.markUnread(id))}>{status === 'unread' ? 'Mark as read' : 'Mark as unread'}</button>
            {pending === undefined && session.live && <button onClick={() => void actions.sleep(id)}>Send to sleep</button>}
            {pending !== undefined && pending !== 'waiting' && <button onClick={() => void actions.stop(id)}>Stop</button>}
            <button disabled={pending !== undefined} onClick={archive}>Archive</button>
          </>
        )}
        <button onClick={rename}>Rename</button>
        <button onClick={() => void actions.regenerateTitle(id)}>New title</button>
        <button disabled={pending !== undefined} onClick={() => void remove().catch((error: Error) => alert(error.message))}>Delete</button>
      </fieldset>
      {problems[id] && <p role="alert">{problems[id].message}</p>}
    </li>
  );
}
