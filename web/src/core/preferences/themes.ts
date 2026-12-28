import tokens from '../../../../design/tokens.json' with { type: 'json' };
import palettes from './theme-palettes.json' with { type: 'json' };
import type { Preferences } from '../../../../src/client/preferences/preferences.generated.ts';

export type Theme = Preferences['appearance.theme'];
export type Scheme = 'light' | 'dark';
type Look = Pick<Preferences, 'appearance.theme' | 'appearance.accent' | 'appearance.tint'>;

export const themes = Object.keys(tokens.theme) as Theme[];
export const accents = tokens.accent;
export const themeColors = (theme: Theme, scheme: Scheme): { window: string; sidebar: string; accent: string | null } => tokens.theme[theme][scheme];

/** The accent the person chose, one of ours or a color of their own; none is the theme's. */
export function accentOf(accent: string | undefined): string | undefined {
  if (accent === undefined) return undefined;
  if (Object.hasOwn(accents, accent)) return accents[accent as keyof typeof accents];
  return /^#[\da-f]{6}$/i.test(accent) ? accent : undefined;
}

export const parts = (color: string) => [1, 3, 5].map((at) => Number.parseInt(color.slice(at, at + 2), 16)) as [number, number, number];
function luminance(color: string): number {
  const [red, green, blue] = parts(color).map((part) => (part / 255 <= 0.04045 ? part / 255 / 12.92 : ((part / 255 + 0.055) / 1.055) ** 2.4)) as [number, number, number];
  return 0.2126 * red + 0.7152 * green + 0.0722 * blue;
}
/** `over` laid on `under`, from 0 to 1. */
export function laid(under: string, over: string, share: number): string {
  const top = parts(over);
  return `#${parts(under).map((part, at) => Math.round(part + (top[at]! - part) * share).toString(16).padStart(2, '0')).join('')}`;
}

/** How well `text` is read over `under`, from 1 to 21, as WCAG measures it. */
export function contrast(text: string, under: string): number {
  const [light, dark] = [luminance(text), luminance(under)].sort((one, other) => other - one) as [number, number];
  return (light + 0.05) / (dark + 0.05);
}

/** Black or white on a fill of the accent: white, unless the color is so light that it is hard to read. */
export const inkOn = (color: string): string => (luminance(color) > 0.36 ? '#000000' : '#ffffff');
/** Black or white over a surface, the one that is read better. */
const inkOver = (color: string): string => (luminance(color) > 0.179 ? '#000000' : '#ffffff');

/** The accent of a Mac on which nobody chose one, and of where the system's is not known. */
const MAC_BLUE = { light: '#007aff', dark: '#0a84ff' };
// Carrier's own surfaces, as `index.css` has them, and its accent, which is the system's
const carrier = { light: { window: '#ffffff', sidebar: '#fafafa', accent: MAC_BLUE.light }, dark: { window: '#0a0a0a', sidebar: '#171717', accent: MAC_BLUE.dark } };
/** The accent a theme gives when the person chose none. */
export const ownAccent = (theme: Theme, scheme: Scheme): string => themeColors(theme, scheme).accent ?? carrier[scheme].accent;

/** What the picture of a theme is drawn with: the theme's three colors, the text over them, a selection, and the sixteen of the terminal. */
export function tileColors(theme: Theme, scheme: Scheme) {
  const { window, sidebar } = theme === 'carrier' ? carrier[scheme] : themeColors(theme, scheme);
  const accent = ownAccent(theme, scheme);
  const selection = laid(window, accent, 0.55);
  return { window, sidebar, accent, ink: inkOver(window), sidebarInk: inkOver(sidebar), selection, selectionInk: inkOver(selection), palette: palettes[theme][scheme] };
}

const mix = (color: string, over: string, share: number) => `color-mix(in oklab, ${color}, ${over} ${share}%)`;
const tints = { off: 0, subtle: 0.06, strong: 0.14 };

/** The solid colors of the window and the sidebar, with the tint: the theme's own color, never the accent the person chose for the buttons. */
export function surfacesOf({ 'appearance.theme': theme, 'appearance.tint': tint }: Pick<Look, 'appearance.theme' | 'appearance.tint'>, scheme: Scheme) {
  const colors = themeColors(theme, scheme);
  const tinted = (surface: string) => laid(surface, colors.accent ?? MAC_BLUE[scheme], tints[tint]);
  const { window, sidebar } = theme === 'carrier' ? carrier[scheme] : colors;
  return { window: tinted(window), sidebar: tinted(sidebar) };
}

/** The variables of `index.css` a look changes. Carrier's own theme with no tint has the surfaces of the file, and the accent of the system. */
export function lookVariables({ 'appearance.theme': theme, 'appearance.accent': chosen, 'appearance.tint': tint }: Look, scheme: Scheme, system: string = MAC_BLUE[scheme]): Record<string, string> {
  const colors = themeColors(theme, scheme);
  const main = accentOf(chosen) ?? colors.accent ?? system;
  const { window, sidebar } = surfacesOf({ 'appearance.theme': theme, 'appearance.tint': tint }, scheme);
  const ink = scheme === 'dark' ? '#ffffff' : '#000000';
  // a line lets through what is under it, or it is lost over a card
  const raised = scheme === 'dark' ? mix(window, ink, 6) : mix(window, '#ffffff', 60);
  return {
    ...((theme !== 'carrier' || tint !== 'off') && {
      '--background': window, '--card': raised, '--popover': raised,
      '--muted': mix(window, ink, 11), '--secondary': mix(window, ink, 11), '--accent': mix(window, ink, 11),
      '--muted-foreground': mix(window, ink, 64), '--border': mix('transparent', ink, 12), '--input': mix(window, ink, 17),
      '--sidebar': sidebar, '--sidebar-accent': mix(sidebar, ink, 8), '--sidebar-border': mix('transparent', ink, 10),
    }),
    '--primary': main, '--primary-foreground': inkOn(main), '--ring': main,
  };
}

type Sizes = Pick<Preferences, 'appearance.textSize' | 'appearance.density' | 'appearance.iconWeight' | 'appearance.mono.family' | 'appearance.mono.ligatures' | 'appearance.mono.size' | 'appearance.mono.lineHeight' | 'chat.textSize' | 'chat.lineSpacing'>;
const codeLines = { tight: 1.35, normal: 1.6, loose: 1.9 };
const chatLines = { tight: 1.4, normal: 1.625, loose: 1.9 };
const rem = (size: number) => `${size / 16}rem`;

const MONO = 'ui-monospace, SFMono-Regular, Menlo, Consolas, monospace';
/** What `appearance.mono.family` has for the font of the system. */
export const SYSTEM_FONT = 'System';
/** The person's font first; one that is no longer installed leaves the system's. */
const monoOf = (family: string) => (family === SYSTEM_FONT ? MONO : `"${family.replace(/["\\]/g, '')}", ${MONO}`);

/** The sizes the person chose, as `index.css` reads them. In `rem`, so that the text size of the whole page moves them all. */
export const sizeVariables = (chosen: Sizes): Record<string, string> => ({
  'font-size': `${chosen['appearance.textSize']}%`,
  '--row-space': chosen['appearance.density'] === 'compact' ? '0.125rem' : '0.375rem',
  '--session-space': chosen['appearance.density'] === 'compact' ? '0.4375rem' : '0.75rem',
  '--session-line-gap': chosen['appearance.density'] === 'compact' ? '0.1875rem' : '0.3125rem',
  '--icon-weight': String(chosen['appearance.iconWeight']),
  '--mono': monoOf(chosen['appearance.mono.family']),
  '--mono-ligatures': chosen['appearance.mono.ligatures'] ? 'normal' : 'none',
  '--code-size': rem(chosen['appearance.mono.size']),
  '--code-line': String(codeLines[chosen['appearance.mono.lineHeight']]),
  '--chat-size': rem(chosen['chat.textSize'] + 1), // a point of the Mac's text is a little more than one here
  '--chat-line': String(chatLines[chosen['chat.lineSpacing']]),
});
