import tokens from '../../../../design/tokens.json' with { type: 'json' };
import type { Preferences } from './preferences.generated.ts';

export type Theme = Preferences['appearance.theme'];
export type Scheme = 'light' | 'dark';
type Look = Pick<Preferences, 'appearance.theme' | 'appearance.accent'>;

export const themes = Object.keys(tokens.theme) as Theme[];
export const accents = tokens.accent;
export const themeColors = (theme: Theme, scheme: Scheme): { window: string; sidebar: string; accent: string | null } => tokens.theme[theme][scheme];

/** The accent the person chose, one of ours or a color of their own; none is the theme's. */
export function accentOf(accent: string | undefined): string | undefined {
  if (accent === undefined) return undefined;
  if (Object.hasOwn(accents, accent)) return accents[accent as keyof typeof accents];
  return /^#[\da-f]{6}$/i.test(accent) ? accent : undefined;
}

/** Black or white, the one that is read better over the color. */
export function inkOn(color: string): string {
  const [red, green, blue] = [1, 3, 5].map((at) => {
    const part = Number.parseInt(color.slice(at, at + 2), 16) / 255;
    return part <= 0.04045 ? part / 12.92 : ((part + 0.055) / 1.055) ** 2.4;
  }) as [number, number, number];
  return 0.2126 * red + 0.7152 * green + 0.0722 * blue > 0.36 ? '#000000' : '#ffffff';
}

const mix = (color: string, over: string, share: number) => `color-mix(in oklab, ${color}, ${over} ${share}%)`;

/** The variables of `index.css` a look changes. Carrier's own theme is what the file says. */
export function lookVariables({ 'appearance.theme': theme, 'appearance.accent': chosen }: Look, scheme: Scheme): Record<string, string> {
  const { window, sidebar, accent } = themeColors(theme, scheme);
  const main = accentOf(chosen) ?? accent;
  const ink = scheme === 'dark' ? '#ffffff' : '#000000';
  const raised = scheme === 'dark' ? mix(window, ink, 6) : mix(window, '#ffffff', 60);
  return {
    ...(theme !== 'carrier' && {
      '--background': window, '--card': raised, '--popover': raised,
      '--muted': mix(window, ink, 11), '--secondary': mix(window, ink, 11), '--accent': mix(window, ink, 11),
      '--muted-foreground': mix(window, ink, 64), '--border': mix(window, ink, 12), '--input': mix(window, ink, 17),
      '--sidebar': sidebar, '--sidebar-accent': mix(sidebar, ink, 8), '--sidebar-border': mix(sidebar, ink, 10),
    }),
    ...(main && { '--primary': main, '--primary-foreground': inkOn(main), '--ring': main }),
  };
}

type Sizes = Pick<Preferences, 'appearance.textSize' | 'appearance.density' | 'appearance.mono.size' | 'appearance.mono.lineHeight' | 'chat.textSize' | 'chat.lineSpacing'>;
const codeLines = { tight: 1.35, normal: 1.6, loose: 1.9 };
const chatLines = { tight: 1.4, normal: 1.625, loose: 1.9 };
const rem = (size: number) => `${size / 16}rem`;

/** The sizes the person chose, as `index.css` reads them. In `rem`, so that the text size of the whole page moves them all. */
export const sizeVariables = (chosen: Sizes): Record<string, string> => ({
  'font-size': `${chosen['appearance.textSize']}%`,
  '--row-space': chosen['appearance.density'] === 'compact' ? '0.125rem' : '0.375rem',
  '--code-size': rem(chosen['appearance.mono.size']),
  '--code-line': String(codeLines[chosen['appearance.mono.lineHeight']]),
  '--chat-size': rem(chosen['chat.textSize'] + 1), // a point of the Mac's text is a little more than one here
  '--chat-line': String(chatLines[chosen['chat.lineSpacing']]),
});
