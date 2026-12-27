import { cn } from 'cn';
import { CheckIcon } from 'lucide-react';
import { useEffect, useRef, useSyncExternalStore, type CSSProperties, type ReactNode } from 'react';
import { ToggleGroup, ToggleGroupItem } from '@/components/ui/toggle-group';
import * as copy from '../../core/copy/copy.generated.ts';
import type { PreferencesStore } from '../../core/preferences/preferences.ts';
import { accentOf, accents, inkOn, themeColors, themes, type Scheme } from '../../core/preferences/themes.ts';
import { accentNames, schemeNames, themeNames } from './look-words.ts';

// Every choice is written as it is made, so the whole page changes with it.

const locale = navigator.language;
type Props = { preferences: PreferencesStore };
const usePreferences = (preferences: PreferencesStore) => useSyncExternalStore(preferences.subscribe, preferences.state);
/** What the page is in now, with the system's when it follows it. */
function useScheme(preferences: PreferencesStore): Scheme {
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
  return (
    <ToggleGroup variant="outline" size="sm" spacing={0} aria-label={copy.appearanceColorScheme(locale)} value={[chosen]} onValueChange={([next]) => next && preferences.set('appearance.colorScheme', next as typeof chosen)}>
      {Object.entries(schemeNames).map(([value, words]) => <ToggleGroupItem key={value} value={value}>{words}</ToggleGroupItem>)}
    </ToggleGroup>
  );
}

function Swatch({ color, words, isChosen, choose, children }: { color: string; words: string; isChosen: boolean; choose(): void; children?: ReactNode }) {
  return (
    <button type="button" role="radio" aria-checked={isChosen} aria-label={words} title={words} onClick={choose} style={{ backgroundColor: color } as CSSProperties} className={cn('flex size-6 items-center justify-center rounded-full border border-foreground/15 outline-none focus-visible:ring-3 focus-visible:ring-ring/50', isChosen && 'ring-2 ring-foreground/60 ring-offset-2 ring-offset-background')}>
      {children}
    </button>
  );
}

/** The theme's own first, then ours, then any color. */
export function AccentChoice({ preferences }: Props) {
  const { 'appearance.theme': theme, 'appearance.accent': chosen } = usePreferences(preferences);
  const scheme = useScheme(preferences);
  const own = themeColors(theme, scheme).accent ?? (scheme === 'dark' ? '#e5e5e5' : '#171717');
  const isCustom = chosen?.startsWith('#') === true;
  const choose = (accent: string | undefined) => () => preferences.set('appearance.accent', accent);
  return (
    <div role="radiogroup" aria-label={copy.appearanceAccent(locale)} className="flex flex-wrap items-center gap-2.5">
      <Swatch color={own} words={copy.appearanceAccentName(locale, { theme: themeNames[theme] })} isChosen={chosen === undefined} choose={choose(undefined)} />
      <span className="h-5 border-l" />
      {Object.entries(accents).map(([name, color]) => <Swatch key={name} color={color} words={accentNames[name] ?? name} isChosen={chosen === name} choose={choose(name)} />)}
      <label title={copy.appearanceCustomAccent(locale)} className={cn('relative size-6 overflow-hidden rounded-full border border-foreground/15 focus-within:ring-3 focus-within:ring-ring/50', isCustom && 'ring-2 ring-foreground/60 ring-offset-2 ring-offset-background')} style={{ background: isCustom ? chosen : 'conic-gradient(red, yellow, lime, aqua, blue, magenta, red)' }}>
        <input type="color" aria-label={copy.appearanceCustomAccent(locale)} className="absolute inset-0 size-full cursor-pointer opacity-0" value={isCustom ? chosen : (accentOf(chosen) ?? own)} onChange={({ target }) => preferences.set('appearance.accent', target.value)} />
      </label>
    </div>
  );
}

/** A sketch of the window in each theme; in a row that scrolls or in a grid. */
export function ThemeChoice({ preferences, inRow = false }: Props & { inRow?: boolean }) {
  const { 'appearance.theme': chosen } = usePreferences(preferences);
  const scheme = useScheme(preferences);
  const mine = useRef<HTMLButtonElement>(null);
  useEffect(() => void mine.current?.scrollIntoView({ block: 'nearest', inline: 'nearest' }), [chosen]);
  return (
    <div role="radiogroup" aria-label={copy.pieceThemes(locale)} className={inRow ? 'flex snap-x gap-3 overflow-x-auto p-1 pb-3' : 'grid grid-cols-[repeat(auto-fill,minmax(8rem,1fr))] gap-3'}>
      {themes.map((theme) => {
        const { window, sidebar, accent } = themeColors(theme, scheme);
        const main = accent ?? (scheme === 'dark' ? '#e5e5e5' : '#171717');
        const isChosen = theme === chosen;
        return (
          <button key={theme} ref={isChosen ? mine : undefined} type="button" role="radio" aria-checked={isChosen} onClick={() => preferences.set('appearance.theme', theme)} className={cn('group/theme flex flex-col gap-1.5 text-left text-xs outline-none', inRow && 'w-32 shrink-0 snap-start')}>
            <span aria-hidden className={cn('flex h-18 overflow-hidden rounded-lg border group-focus-visible/theme:ring-3 group-focus-visible/theme:ring-ring/50', isChosen && 'border-primary ring-2 ring-primary')} style={{ backgroundColor: window, color: inkOn(window) }}>
              <span className="flex w-1/3 flex-col gap-1 p-2" style={{ backgroundColor: sidebar }}><i className="h-1 w-4 rounded-full bg-current opacity-40" /><i className="h-1 w-5 rounded-full bg-current opacity-25" /><i className="h-1 w-3 rounded-full bg-current opacity-25" /></span>
              <span className="flex flex-1 flex-col justify-between p-2"><i className="h-1 w-10 rounded-full bg-current opacity-30" /><i className="h-2.5 w-7 self-end rounded-full" style={{ backgroundColor: main }} /></span>
            </span>
            <span className={cn('flex items-center gap-1 px-0.5', isChosen ? 'font-medium' : 'text-muted-foreground')}>{isChosen && <CheckIcon className="size-3" />}{themeNames[theme]}</span>
          </button>
        );
      })}
    </div>
  );
}
