import { useSyncExternalStore } from 'react';
import type { DeviceList } from '../../core/audio/device-list.ts';
import type { DeviceTest } from '../../core/audio/device-test.ts';
import type { AudioSide, AudioUse } from '../../core/audio/devices.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { PreferencesStore } from '../../core/preferences/preferences.ts';

export type AudioParts = { list: DeviceList; test: DeviceTest };
/** With no design yet: the microphone and the speaker of dictation and calls, and a test of each. */
export function AudioPage({ list, test, preferences, locale }: AudioParts & { preferences: PreferencesStore; locale: string }) {
  const { 'audio.shared': shared } = useSyncExternalStore(preferences.subscribe, preferences.state);
  useSyncExternalStore(list.subscribe, list.state);
  const { use: tested, level, failure } = useSyncExternalStore(test.subscribe, test.state);
  const row = (side: AudioSide, use: AudioUse) => {
    const { devices, picked, isMissing, system } = list.row(side, use);
    const title = side === 'input' ? copy.dictationItemMicrophone(locale) : copy.audioOutput(locale);
    const missing = picked && (system ? copy.audioMissing(locale, { name: picked.name, used: system }) : copy.audioMissingAll(locale, { name: picked.name }));
    return (
      <p key={`${side} ${use}`}>
        {title} ({use}){' '}
        <select aria-label={`${title} ${use}`} value={picked?.id ?? ''} onChange={({ target }) => list.pick(side, use, devices.find(({ id }) => id === target.value))}>
          <option value="">{system ? copy.audioAutomatic(locale, { name: system }) : copy.callsAutomatic(locale)}</option>
          {[...devices, ...(isMissing && picked ? [picked] : [])].map(({ id, name }) => <option key={id} value={id}>{name}</option>)}
        </select>{' '}
        {side === 'output' && <button onClick={() => void test.play(use).catch(() => {})}>{copy.audioPlay(locale)}</button>}
        {side === 'input' && (tested === use ? <><meter value={level} /> <button onClick={test.stop}>{copy.audioTestStop(locale)}</button></> : <button onClick={() => (test.isBusy() ? alert(copy.audioTestBusy(locale)) : test.start(use))}>{copy.audioTest(locale)}</button>)}
        {isMissing && missing} {side === 'input' && failure?.use === use && <span role="alert">{failure.cause.message}</span>}
      </p>
    );
  };
  return (
    <section aria-label="Audio">
      <h2>Audio</h2>
      <label><input type="checkbox" checked={shared} onChange={({ target }) => preferences.set('audio.shared', target.checked)} /> {copy.audioShared(locale)}</label>
      {(shared ? (['dictation'] as const) : (['dictation', 'call'] as const)).flatMap((use) => [row('input', use), row('output', use)])}
    </section>
  );
}
