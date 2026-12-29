import { cn } from 'cn';
import { useSyncExternalStore } from 'react';
import { PlusIcon } from '@/components/icons';
import { Segmented } from '@/components/Segmented';
import { RadioGroup, RadioGroupItem } from '@/components/ui/radio-group';
import { Separator } from '@/components/ui/separator';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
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
      <RadioGroupItem value={OWN} aria-label={copy.appearanceAccentName(locale, { theme: themeNames[theme] })} title={copy.appearanceAccentName(locale, { theme: themeNames[theme] })} className="flex aspect-auto h-7 w-auto items-center gap-1.5 rounded-full border-0 bg-foreground/7 px-2.5 text-xs after:hidden hover:bg-foreground/12 data-checked:bg-foreground/12 data-checked:text-foreground data-checked:ring-2 data-checked:ring-foreground/60 dark:bg-foreground/7 dark:data-checked:bg-foreground/12">
        <span aria-hidden className="size-3.5 rounded-full" style={{ backgroundColor: own }} />{copy.appearanceTheme(locale)}
      </RadioGroupItem>
      <Separator orientation="vertical" className="mx-1 h-5 self-center!" />
      {Object.entries(accents).map(([name, color]) => <Swatch key={name} value={name} color={color} words={accentNames[name] ?? name} />)}
      <label title={copy.appearanceCustomAccent(locale)} className={cn('relative grid size-6 place-items-center overflow-hidden rounded-full border border-foreground/15 bg-foreground/7 text-muted-foreground hover:bg-foreground/12 focus-within:ring-3 focus-within:ring-ring/50', isCustom && 'ring-2 ring-foreground/60 ring-offset-2 ring-offset-background')} style={isCustom ? { background: chosen } : undefined}>
        {isCustom === false && <PlusIcon className="size-3.5" />}
        <input type="color" aria-label={copy.appearanceCustomAccent(locale)} className="absolute inset-0 size-full cursor-pointer opacity-0" value={isCustom ? chosen : (accentOf(chosen) ?? own)} onChange={({ target }) => preferences.set('appearance.accent', target.value)} />
      </label>
    </RadioGroup>
  );
}
