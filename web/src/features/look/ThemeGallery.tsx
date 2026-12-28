import { cn } from 'cn';
import { CheckIcon, ChevronLeftIcon, ChevronRightIcon } from '@/components/icons';
import { useEffect, useRef, useState, useSyncExternalStore, type ComponentProps } from 'react';
import { Button } from '@/components/ui/button';
import { Label } from '@/components/ui/label';
import { RadioGroup, RadioGroupItem } from '@/components/ui/radio-group';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { themes, type Theme } from '../../core/preferences/themes.ts';
import { useScheme } from './LookChoices.tsx';
import { themeNames } from './look-words.ts';
import { ThemeTile } from './ThemeTile.tsx';

const locale = navigator.language;
const ROWS = 3;

/** Every theme as its picture, in three rows that scroll sideways. Up and down go by one, left and right by a column. */
export function ThemeGallery({ preferences }: { preferences: PreferencesStore }) {
  const { 'appearance.theme': chosen } = useSyncExternalStore(preferences.subscribe, preferences.state);
  const scheme = useScheme(preferences);
  const list = useRef<HTMLDivElement>(null);
  const mine = useRef<HTMLLabelElement>(null);
  const [more, setMore] = useState({ before: false, after: false });
  const look = () => {
    const { scrollLeft, scrollWidth, clientWidth } = list.current!;
    setMore({ before: scrollLeft > 1, after: scrollLeft < scrollWidth - clientWidth - 1 });
  };
  useEffect(() => {
    const sizes = new ResizeObserver(look);
    sizes.observe(list.current!);
    return () => sizes.disconnect();
  }, []);
  useEffect(() => void mine.current?.scrollIntoView({ block: 'nearest', inline: 'nearest' }), [chosen]);
  const choose = (theme: Theme) => preferences.set('appearance.theme', theme);
  const press: ComponentProps<typeof RadioGroup>['onKeyDown'] = (event) => {
    const by = { ArrowUp: -1, ArrowDown: 1, ArrowLeft: -ROWS, ArrowRight: ROWS }[event.key];
    if (by === undefined) return;
    event.preventBaseUIHandler();
    event.preventDefault();
    const next = themes[themes.indexOf(chosen) + by];
    if (next === undefined) return;
    choose(next);
    list.current?.querySelector<HTMLElement>(`[data-theme="${next}"] [role=radio]`)?.focus({ preventScroll: true });
  };
  const arrow = (isShown: boolean, words: string, by: number, place: string) => isShown && (
    <Button variant="outline" size="icon" className={cn('absolute top-1/2 -translate-y-1/2 bg-popover shadow-md active:not-aria-[haspopup]:-translate-y-1/2 dark:bg-popover', place)} aria-label={words} title={words} onClick={() => list.current!.scrollBy({ left: by * list.current!.clientWidth * 0.85, behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'auto' : 'smooth' })}>
      {by < 0 ? <ChevronLeftIcon /> : <ChevronRightIcon />}
    </Button>
  );
  return (
    <div className="relative">
      <RadioGroup ref={list} aria-label={copy.pieceThemes(locale)} value={chosen} onValueChange={choose} onKeyDown={press} onScroll={look} className="no-scrollbar grid-flow-col grid-rows-3 auto-cols-[max(9rem,calc((100%-3rem)/3.5))] scroll-px-3 gap-1 overflow-x-auto p-3">
        {themes.map((theme) => (
          <Label key={theme} ref={theme === chosen ? mine : undefined} data-theme={theme} className="relative flex-col items-stretch gap-1.5 rounded-xl p-1 text-xs font-normal hover:bg-muted">
            <RadioGroupItem value={theme} className="peer absolute opacity-0" />
            <span className="rounded-lg peer-focus-visible:ring-3 peer-focus-visible:ring-ring/50 peer-data-checked:outline-2 peer-data-checked:outline-primary"><ThemeTile {...{ theme, scheme }} /></span>
            <span className="flex items-center justify-center gap-1 truncate">{theme === chosen && <CheckIcon className="size-3" />}{themeNames[theme]}</span>
          </Label>
        ))}
      </RadioGroup>
      {arrow(more.before, copy.pieceThemesEarlier(locale), -1, 'left-2')}
      {arrow(more.after, copy.pieceThemesMore(locale), 1, 'right-2')}
    </div>
  );
}
