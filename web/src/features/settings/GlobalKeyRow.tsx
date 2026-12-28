import { useState, useSyncExternalStore } from 'react';
import { Row } from '@/components/Rows';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { comboWords, globalComboOf, globalPress } from '../../core/preferences/global-keys.ts';
import type { Preferences } from '../../../../src/client/preferences/preferences.ts';
import type { GlobalKey } from '../../platform/desktop-bridge.ts';
import { KeyRecorder } from './KeyRecorder.tsx';
import { usePreferences } from './preference-rows.tsx';
import type { SettingsProps } from './settings-props.ts';

const locale = navigator.language;
type Name = 'awake.shortcut' | 'dictation.shortcut' | 'call.shortcut.call' | 'call.shortcut.mute' | 'call.shortcut.hangUp';
const taken: Record<Name, string> = {
  'awake.shortcut': copy.callsShortcutTakenByAwake(locale), 'dictation.shortcut': copy.awakeShortcutDictation(locale),
  'call.shortcut.call': copy.callsShortcutTakenByCalls(locale), 'call.shortcut.mute': copy.callsShortcutTakenByCalls(locale), 'call.shortcut.hangUp': copy.callsShortcutTakenByCalls(locale),
};
/** Call and Hang up are never both live, so they can have the same keys. */
const canShare = (one: Name, other: Name) => one !== other && [one, other].every((name) => name === 'call.shortcut.call' || name === 'call.shortcut.hangUp');
const nameOf: Record<Name, GlobalKey> = { 'awake.shortcut': 'keepAwake', 'dictation.shortcut': 'dictate', 'call.shortcut.call': 'call', 'call.shortcut.mute': 'mute', 'call.shortcut.hangUp': 'hangUp' };

/** The keys of something that is done from any app. */
export function GlobalKeyRow({ desktop, preferences, platform, name, title, detail }: Pick<SettingsProps, 'preferences' | 'platform'> & { desktop: NonNullable<SettingsProps['desktop']>; name: Name; title: string; detail: string }) {
  const chosen = usePreferences(preferences);
  const { refused } = useSyncExternalStore(desktop.keys.subscribe, desktop.keys.state);
  const [problem, setProblem] = useState<string>();
  const comboFor = (one: Name) => globalComboOf(chosen[one] ?? '');
  const combo = comboFor(name);
  const isHeld = combo !== undefined && refused.includes(nameOf[name]);
  const problemOf = (next: string) => {
    const other = (Object.keys(taken) as Name[]).find((one) => one !== name && canShare(one, name) === false && comboFor(one) === next);
    return other && taken[other];
  };
  return (
    <Row title={title} detail={detail} problem={problem ?? (isHeld ? copy.awakeShortcutTaken(locale, { keys: comboWords(combo, platform.mac) }) : undefined)}>
      <KeyRecorder hasButtons label={title} combo={combo} mac={platform.mac} read={(press) => globalPress(press, platform)} problemOf={problemOf} save={(next) => preferences.set(name, (next ?? '') as Preferences[Name])} said={setProblem} />
    </Row>
  );
}
