import { useId, useSyncExternalStore, type ReactNode } from 'react';
import { ChoiceSelect, type Choice } from '@/components/ChoiceSelect';
import { Row } from '@/components/Rows';
import { Slider } from '@/components/ui/slider';
import { Switch } from '@/components/ui/switch';
import type { Preferences, PreferencesStore } from '../../core/preferences/preferences.ts';

// Rows whose control is one preference: what is chosen is kept as it is chosen.

type NameOf<Kind> = { [Name in keyof Preferences]-?: NonNullable<Preferences[Name]> extends Kind ? Name : never }[keyof Preferences];
type Common<Name> = { preferences: PreferencesStore; name: Name; title: string; detail?: ReactNode; disabled?: boolean };
export const usePreferences = (preferences: PreferencesStore) => useSyncExternalStore(preferences.subscribe, preferences.state);

export function SwitchRow({ preferences, name, title, detail, disabled }: Common<NameOf<boolean>>) {
  const id = useId();
  const isOn = usePreferences(preferences)[name] === true;
  return <Row htmlFor={id} title={title} detail={detail}><Switch id={id} disabled={disabled} checked={isOn} onCheckedChange={(on) => preferences.set(name, on)} /></Row>;
}

export function SelectRow<Name extends NameOf<string | number>>({ preferences, name, title, detail, disabled, choices }: Common<Name> & { choices: Choice<NonNullable<Preferences[Name]> & (string | number)>[] }) {
  const value = usePreferences(preferences)[name] as (NonNullable<Preferences[Name]> & (string | number)) | undefined;
  return <Row title={title} detail={detail}><ChoiceSelect label={title} value={value} choices={choices} disabled={disabled} choose={(next) => preferences.set(name, next as Preferences[Name])} /></Row>;
}

export function SliderRow({ preferences, name, title, detail, disabled, min, max, step = 1, words }: Common<NameOf<number>> & { min: number; max: number; step?: number; words(value: number): string }) {
  const value = usePreferences(preferences)[name] as number;
  return (
    <Row title={title} detail={detail}>
      <Slider className="data-horizontal:w-40" aria-label={title} disabled={disabled} min={min} max={max} step={step} value={[value]} onValueChange={(next) => preferences.set(name, Array.isArray(next) ? next[0] : next)} />
      <span className="w-14 text-right text-xs text-muted-foreground tabular-nums">{words(value)}</span>
    </Row>
  );
}

/** The choices of a preference from the names of its values. */
export const choicesOf = <Value extends string>(names: Record<Value, string>): Choice<Value>[] => (Object.entries(names) as [Value, string][]).map(([value, words]) => ({ value, words }));
