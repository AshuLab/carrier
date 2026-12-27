import { cn } from 'cn';
import { useSyncExternalStore } from 'react';
import { Segmented } from '@/components/Segmented';
import { RadioGroup, RadioGroupItem } from '@/components/ui/radio-group';
import { Separator } from '@/components/ui/separator';
import * as copy from '../../core/copy/copy.generated.ts';
import type { PreferencesStore } from '../../core/preferences/preferences.ts';
import { accentOf, accents, ownAccent, type Scheme } from '../../core/preferences/themes.ts';
import { accentNames, schemeNames, themeNames } from './look-words.ts';

// Every choice is written as it is made, so the whole page changes with it.

const locale = navigator.language;
type Props = { preferences: PreferencesStore };
const usePreferences = (preferences: PreferencesStore) => useSyncExternalStore(preferences.subscribe, preferences.state);
/** What the page is in now, with the system's when it follows it. */
export function useScheme(preferences: PreferencesStore): Scheme {
  const { 'appearance.colorScheme': chosen } = usePreferences(preferences);
  const isSystemDark = useSyncExternalStore((changed) => {
    const system = matchMedia('(prefers-color-scheme: dark)');
    system.addEventListener('change', changed);
    return () => system.removeEventListener('change', changed);
  }, () => matchMedia('(prefers-color-scheme: dark)').matches);
  return chosen === 'system' ? (isSystemDark ? 'dark' : 'light') : chosen;
}

export function SchemeChoice({ preferences }: Props) {
  const { 'appearance.colorScheme': chosen } = usePreferences(preferences);
  return <Segmented label={copy.appearanceColorScheme(locale)} value={chosen} choices={Object.entries(schemeNames).map(([value, words]) => ({ value: value as typeof chosen, words }))} choose={(next) => preferences.set('appearance.colorScheme', next)} />;
}

const Swatch = ({ value, color, words }: { value: string; color: string; words: string }) => (
  <RadioGroupItem value={value} aria-label={words} title={words} style={{ backgroundColor: color }} className="size-6 items-center justify-center border-foreground/15 after:-inset-1 data-checked:ring-2 data-checked:ring-foreground/60 data-checked:ring-offset-2 data-checked:ring-offset-background" />
);

const OWN = 'own';
/** The theme's own first, then ours, then any color. */
export function AccentChoice({ preferences }: Props) {
  const { 'appearance.theme': theme, 'appearance.accent': chosen } = usePreferences(preferences);
  const scheme = useScheme(preferences);
  const own = ownAccent(theme, scheme);
  const isCustom = chosen?.startsWith('#') === true;
  return (
    <RadioGroup aria-label={copy.appearanceAccent(locale)} className="flex w-auto flex-wrap items-center gap-2.5" value={isCustom ? '' : chosen ?? OWN} onValueChange={(accent: string) => preferences.set('appearance.accent', accent === OWN ? undefined : accent)}>
      <Swatch value={OWN} color={own} words={copy.appearanceAccentName(locale, { theme: themeNames[theme] })} />
      <Separator orientation="vertical" className="h-5 self-center" />
      {Object.entries(accents).map(([name, color]) => <Swatch key={name} value={name} color={color} words={accentNames[name] ?? name} />)}
      <label title={copy.appearanceCustomAccent(locale)} className={cn('relative size-6 overflow-hidden rounded-full border border-foreground/15 focus-within:ring-3 focus-within:ring-ring/50', isCustom && 'ring-2 ring-foreground/60 ring-offset-2 ring-offset-background')} style={{ background: isCustom ? chosen : 'conic-gradient(red, yellow, lime, aqua, blue, magenta, red)' }}>
        <input type="color" aria-label={copy.appearanceCustomAccent(locale)} className="absolute inset-0 size-full cursor-pointer opacity-0" value={isCustom ? chosen : (accentOf(chosen) ?? own)} onChange={({ target }) => preferences.set('appearance.accent', target.value)} />
      </label>
    </RadioGroup>
  );
}
