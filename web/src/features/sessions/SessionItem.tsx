import { useState, useSyncExternalStore } from 'react';
import type { SessionActions } from '../../core/sessions/actions.ts';
import { pendingWork } from '../../core/sessions/activity.ts';
import { archiveNote } from '../../core/sessions/archive.ts';
import type { SessionRow } from '../../core/sessions/rows.ts';
import { snoozeOffers } from '../../core/sessions/snooze.ts';
import { lossWords, stopsWords } from './loss-words.ts';

type Props = { row: SessionRow; actions: SessionActions; looking: boolean; /** Whether deleting asks first. */ asks: boolean; now: number; open(): void; gone(): void; /** Shows only the ones of its project. */ filterBy?(): void };

export function SessionItem({ row: { session, status, project, snoozed }, actions, looking, asks, now, open, gone, filterBy }: Props) {
  const { saving, problems } = useSyncExternalStore(actions.changes.subscribe, actions.changes.state);
  const { id } = session;
  const title = session.title ?? 'Untitled';
  const pending = pendingWork(session);
  const note = session.archived ? archiveNote(session, now) : undefined;
  const archive = async () => {
    if (await actions.archive(session, (stops) => confirm(stopsWords(stops)))) gone();
  };
  const remove = async () => {
    const losses = await actions.losses([session], asks);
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
            {snoozed ? <button onClick={() => void actions.snooze(id, null)}>Bring back</button> : <Snooze now={now} disabled={pending !== undefined} snooze={(until) => void actions.snooze(id, until)} />}
            <button disabled={looking} onClick={() => void (status === 'unread' ? actions.markRead(session) : actions.markUnread(id))}>{status === 'unread' ? 'Mark as read' : 'Mark as unread'}</button>
            {pending === undefined && session.live && <button onClick={() => void actions.sleep(id)}>Send to sleep</button>}
            {pending !== undefined && pending !== 'waiting' && <button onClick={() => void actions.stop(id)}>Stop</button>}
            <button disabled={pending !== undefined} onClick={() => void archive()}>Archive</button>
          </>
        )}
        {filterBy && <button onClick={filterBy}>Filter by “{session.scratch ? 'Scratch' : project}”</button>}
        <button onClick={rename}>Rename</button>
        <button onClick={() => void actions.regenerateTitle(id)}>New title</button>
        <button disabled={pending !== undefined} onClick={() => void remove().catch((error: Error) => alert(error.message))}>Delete</button>
      </fieldset>
      {problems[id] && <p role="alert">{problems[id].message}</p>}
    </li>
  );
}

function Snooze({ now, disabled, snooze }: { now: number; disabled: boolean; snooze(until: number): void }) {
  const [custom, setCustom] = useState('');
  const until = Date.parse(custom);
  return (
    <>
      {snoozeOffers(now).map(({ option, until: at }) => <button key={option} disabled={disabled} onClick={() => snooze(at)}>{option}</button>)}
      <input type="datetime-local" aria-label="Snooze until" disabled={disabled} value={custom} onChange={({ target }) => setCustom(target.value)} />
      {until > now && <button disabled={disabled} onClick={() => snooze(until)}>Snooze</button>}
    </>
  );
}
