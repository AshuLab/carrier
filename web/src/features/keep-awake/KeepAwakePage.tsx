import { useSyncExternalStore } from 'react';
import * as copy from '../../core/copy/copy.generated.ts';
import type { KeepAwake } from '../../core/keep-awake/keep-awake.ts';
import { awakeLengths, graceLengths, lengthOf } from '../../core/keep-awake/rules.ts';
import { batteryWords, graceWords, lengthWords, statusWords, toggleWords } from '../../core/keep-awake/words.ts';
import type { Preferences, PreferencesStore } from '../../core/preferences/preferences.ts';

const batteryRules: Preferences['awake.battery'][] = ['never', 'below30', 'below20', 'below10', 'pluggedIn'];

/** Settings › Keep awake, with no design yet. */
export function KeepAwakePage({ awake, preferences, locale }: { awake: KeepAwake; preferences: PreferencesStore; locale: string }) {
  const { decision, now } = useSyncExternalStore(awake.subscribe, awake.state);
  const chosen = useSyncExternalStore(preferences.subscribe, preferences.state);
  const check = (name: 'awake.agents' | 'awake.screen' | 'awake.notify', label: string) => (
    <p><label><input type="checkbox" checked={chosen[name]} onChange={({ target }) => preferences.set(name, target.checked)} /> {label}</label></p>
  );
  return (
    <section aria-label={copy.awakeMenuKeepAwake(locale)}>
      <h2>{copy.awakeMenuKeepAwake(locale)}</h2>
      <p role="status">{statusWords(decision, chosen, now, locale)}</p>
      <button onClick={awake.toggle}>{toggleWords(decision, chosen, locale)}</button>
      <p>
        <label>{copy.awakeRowLength(locale)} <select value={lengthOf(chosen['awake.minutes'])} onChange={({ target }) => preferences.set('awake.minutes', Number(target.value))}>
          {awakeLengths.map((minutes) => <option key={minutes} value={minutes}>{lengthWords(minutes, locale)}</option>)}
        </select></label>
      </p>
      {check('awake.agents', copy.awakeRowAgents(locale))}
      <p>
        <label>{copy.awakeRowGrace(locale)} <select value={chosen['awake.grace']} onChange={({ target }) => preferences.set('awake.grace', Number(target.value))}>
          {graceLengths.map((minutes) => <option key={minutes} value={minutes}>{graceWords(minutes, locale)}</option>)}
        </select></label>
      </p>
      <p>
        <label>{copy.awakeRowBattery(locale)} <select value={chosen['awake.battery']} onChange={({ target }) => preferences.set('awake.battery', target.value as Preferences['awake.battery'])}>
          {batteryRules.map((rule) => <option key={rule} value={rule}>{batteryWords(rule, locale)}</option>)}
        </select></label>
      </p>
      {check('awake.screen', copy.awakeRowScreen(locale))}
      {check('awake.notify', copy.awakeRowNotify(locale))}
      <button onClick={() => preferences.reset('keepAwake')}>Reset</button>
    </section>
  );
}
