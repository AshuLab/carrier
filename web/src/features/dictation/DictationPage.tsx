import { useState, useSyncExternalStore } from 'react';
import type { Dictation } from '../../core/dictation/dictation.ts';
import { dictationHistory } from '../../core/dictation/history.ts';
import { figures, timeSaved } from '../../core/dictation/statistics.ts';
import type { PreferencesStore } from '../../core/preferences/preferences.ts';
import { useResource } from '../useResource.ts';

/** What was dictated, with no design yet. */
export function DictationPage({ dictation, preferences }: { dictation: Dictation; preferences: PreferencesStore }) {
  const { value } = useResource(dictation.kept);
  const { 'dictation.statistics.wpm': pace } = useSyncExternalStore(preferences.subscribe, preferences.state);
  const [query, setQuery] = useState('');
  const [problem, setProblem] = useState<string>();
  const run = (act: Promise<unknown>) => void act.then(() => setProblem(undefined), (error: Error) => setProblem(error.message));
  const { total } = figures(value?.counts ?? [], 30, new Date());
  const { days, matched } = dictationHistory(value?.entries ?? [], { query });
  return (
    <section aria-label="Dictation">
      <h2>Dictation</h2>
      {dictation.missing() === 'noRecognizer' && <p>There is no speech engine here yet.</p>}
      {problem && <p role="alert">{problem}</p>}
      <p>
        30 days: {total.dictations} dictations, {total.words} words, {Math.round(timeSaved(total, pace) / 60)} min saved{' '}
        <button onClick={() => run(dictation.resetStatistics())}>Reset statistics</button>
      </p>
      <input type="search" aria-label="Search dictations" value={query} onChange={({ target }) => setQuery(target.value)} /> {matched}
      {days.map(({ day, entries }) => (
        <ul key={day} aria-label={day}>
          {entries.map(({ id, text, cleaned }) => (
            <li key={id}>
              {cleaned ?? text} <button onClick={() => run(dictation.remove(id))}>Delete</button>
            </li>
          ))}
        </ul>
      ))}
    </section>
  );
}
