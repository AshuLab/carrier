import { cn } from 'cn';
import type { CSSProperties, ReactNode } from 'react';
import type { Preferences } from '../../../../src/client/preferences/preferences.ts';

type Style = Preferences['dictation.widget.style'];
type Theme = Preferences['dictation.widget.theme'];
/** The boxes of the Mac app: how wide, how big the words and how many lines of them. A pill has none. */
const boxes = {
  small: { width: 'w-[340px]', text: 'text-xs h-[2lh]' },
  medium: { width: 'w-[420px]', text: 'text-sm h-[3lh]' },
  large: { width: 'w-[540px]', text: 'text-[17px] leading-snug h-[4lh]' },
};
/** A page cannot blur what is behind its window, so the glass is only see-through. `dark` gives what is inside the colors that are read over them. */
const surfaces: Record<Theme, string> = {
  accent: 'border bg-popover text-popover-foreground',
  black: 'dark border border-white/15 bg-black/92 text-foreground',
  glassDark: 'dark border border-transparent bg-black/70 text-foreground',
  clear: 'border bg-popover/65 text-popover-foreground',
  glow: 'dark border border-white/20 bg-[linear-gradient(to_right,oklch(from_var(--glow)_0.42_c_calc(h-40)/0.92),oklch(from_var(--glow)_0.42_c_h/0.92),oklch(from_var(--glow)_0.42_c_calc(h+40)/0.92))] text-foreground',
};

/** What a theme is made of. */
export const WidgetSurface = ({ theme, className, children }: { theme: Theme; className?: string; children: ReactNode }) => <div style={{ '--glow': 'var(--primary)' } as CSSProperties} className={cn(surfaces[theme], className)}>{children}</div>;

type Props = { style: Style; theme: Theme; /** The words, when they are shown: the last ones, that fit in the lines of the style. */ text?: string; notice?: ReactNode; /** Round the box. */ halo?: ReactNode; children: ReactNode };

/** The look of a dictation over the other apps: its words and, under them, a row with what it does. */
export function WidgetBox({ style, theme, text, notice, halo, children }: Props) {
  const box = style === 'pill' ? undefined : boxes[style];
  return (
    <div className="relative max-w-full [--corner:20px]">
      {halo}
      <WidgetSurface theme={theme} className={cn('flex max-w-full flex-col gap-1 overflow-hidden rounded-[20px]', box || notice ? 'p-2' : 'p-1.5', box?.width ?? (notice ? 'w-[340px]' : 'w-max'))}>
        {notice}
        {box && text !== undefined && <div className={cn('mx-2 mt-1 flex flex-col justify-end overflow-hidden', box.text)}><p className="wrap-anywhere">{text}</p></div>}
        <div className="flex items-center gap-1 text-xs text-current/75">{children}</div>
      </WidgetSurface>
    </div>
  );
}
