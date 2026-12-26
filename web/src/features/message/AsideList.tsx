import { useState, useSyncExternalStore } from 'react';
import type { AsideMessages } from '../../core/message/aside.ts';

type Props = { aside: AsideMessages; box: Parameters<AsideMessages['put']>[0]; empty: boolean; origin: string };

/** Puts what is written aside, or brings back one that was. */
export function AsideList({ aside, box, empty, origin }: Props) {
  const { messages } = useSyncExternalStore(aside.subscribe, aside.state);
  const [problem, setProblem] = useState('');
  const run = (action: Promise<void>) => {
    setProblem('');
    action.catch((error: Error) => setProblem(error.message));
  };
  if (empty === false) return <><button type="button" onClick={() => run(aside.put(box, origin))}>Put aside</button> {problem && <p role="alert">{problem}</p>}</>;
  return (
    <details>
      <summary>{messages.length} put aside</summary>
      <ul>
        {messages.map(({ id, text, files, origin: from }) => (
          <li key={id}>
            <button type="button" onClick={() => run(aside.take(id, box))}>{text.slice(0, 80) || files.join(', ')}</button> {from} <button type="button" onClick={() => run(aside.remove(id))}>Delete</button>
          </li>
        ))}
      </ul>
      {problem && <p role="alert">{problem}</p>}
    </details>
  );
}
