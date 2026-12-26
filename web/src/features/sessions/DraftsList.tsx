import { useState, useSyncExternalStore } from 'react';
import type { NewSessionDraft, SessionsStore } from '../../core/sessions/sessions.ts';

type Props = { store: SessionsStore; open(draft: NewSessionDraft): Promise<void>; remove(draftId: string): Promise<unknown> };

/** The new sessions of a host that were written and not sent. */
export function DraftsList({ store, open, remove }: Props) {
  const [problem, setProblem] = useState('');
  const { drafts, refused } = useSyncExternalStore(store.subscribe, store.state);
  const run = (action: Promise<unknown>) => {
    setProblem('');
    action.catch((error: Error) => setProblem(error.message));
  };
  const shown = problem || refused?.message;
  return (
    <>
      {shown && <p role="alert">{shown}</p>}
      {drafts.length > 0 && <h2>Not sent</h2>}
      <ul>
        {drafts.map((draft) => (
          <li key={draft.id}>
            <button onClick={() => run(open(draft))}>{draft.text || draft.files[0]?.name}</button> <button onClick={() => run(remove(draft.id))}>Delete</button>
          </li>
        ))}
      </ul>
    </>
  );
}
