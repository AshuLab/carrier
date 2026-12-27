import { useState, useSyncExternalStore } from 'react';
import type { Dictation } from '../../core/dictation/dictation.ts';
import { dictationHistory } from '../../core/dictation/history.ts';
import { figures, timeSaved } from '../../core/dictation/statistics.ts';
import type { RecordingPlayer } from '../../core/dictation/recording.ts';
import type { DictationSounds } from '../../core/dictation/sounds.ts';
import type { PreferencesStore } from '../../core/preferences/preferences.ts';
import { useResource } from '../useResource.ts';

/** What was dictated, with no design yet. */
type Props = { dictation: Dictation; recording: RecordingPlayer; sounds?: DictationSounds; preferences: PreferencesStore };
export function DictationPage({ dictation, recording, sounds, preferences }: Props) {
  const { value } = useResource(dictation.kept);
  const played = useSyncExternalStore(recording.subscribe, recording.state);
  const { 'dictation.statistics.wpm': pace, 'dictation.history.keepAudio': keepAudio } = useSyncExternalStore(preferences.subscribe, preferences.state);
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
      <p>
        <label><input type="checkbox" checked={keepAudio} onChange={({ target }) => preferences.set('dictation.history.keepAudio', target.checked)} /> Keep the audio</label>{' '}
        {value?.audio.files ?? 0} files, {value?.audio.bytes ?? 0} bytes <button onClick={() => confirm('Delete all the audio?') && run(dictation.deleteAllAudio())}>Delete all audio</button>
        {sounds && <><button onClick={() => sounds.try('start')}>Start sound</button><button onClick={() => sounds.try('end')}>End sound</button></>}
      </p>
      {played.problem && <p role="alert">{played.problem.message}</p>}
      <input type="search" aria-label="Search dictations" value={query} onChange={({ target }) => setQuery(target.value)} /> {matched}
      {days.map(({ day, entries }) => (
        <ul key={day} aria-label={day}>
          {entries.map(({ id, text, cleaned, hasAudio }) => (
            <li key={id}>
              {cleaned ?? text}{' '}
              {hasAudio && (played.id === id && played.isPlaying ? <button onClick={recording.pause}>Pause {Math.floor(played.at)} s</button> : <button onClick={() => void recording.play(id)}>Play</button>)}{' '}
              <button onClick={() => {
                if (played.id === id) recording.close();
                run(dictation.remove(id));
              }}>Delete</button>
            </li>
          ))}
        </ul>
      ))}
    </section>
  );
}
