import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { Theme } from '../../core/preferences/themes.ts';

const locale = navigator.language;
export const themeNames: Record<Theme, string> = {
  carrier: copy.choiceThemeCarrier(locale), graphite: copy.choiceThemeGraphite(locale), ocean: copy.choiceThemeOcean(locale), forest: copy.choiceThemeForest(locale),
  sunset: copy.choiceThemeSunset(locale), paper: copy.choiceThemePaper(locale), rose: copy.choiceThemeRose(locale), lavender: copy.choiceThemeLavender(locale),
  midnight: copy.choiceThemeMidnight(locale), solarized: copy.choiceThemeSolarized(locale), nord: copy.choiceThemeNord(locale), gruvbox: copy.choiceThemeGruvbox(locale),
  dracula: copy.choiceThemeDracula(locale), tokyoNight: copy.choiceThemeTokyoNight(locale), catppuccin: copy.choiceThemeCatppuccin(locale), oneDark: copy.choiceThemeOneDark(locale),
  monokai: copy.choiceThemeMonokai(locale), rosePine: copy.choiceThemeRosePine(locale), everforest: copy.choiceThemeEverforest(locale), ayu: copy.choiceThemeAyu(locale),
  kanagawa: copy.choiceThemeKanagawa(locale), flexoki: copy.choiceThemeFlexoki(locale), vitesse: copy.choiceThemeVitesse(locale), synthwave: copy.choiceThemeSynthwave(locale),
  cobalt2: copy.choiceThemeCobalt2(locale), zenburn: copy.choiceThemeZenburn(locale), vesper: copy.choiceThemeVesper(locale), crimson: copy.choiceThemeCrimson(locale),
  obsidian: copy.choiceThemeObsidian(locale), matrix: copy.choiceThemeMatrix(locale), cyberpunk: copy.choiceThemeCyberpunk(locale), shadesOfPurple: copy.choiceThemeShadesOfPurple(locale),
};
export const accentNames: Record<string, string> = {
  blue: copy.choiceAccentBlue(locale), purple: copy.choiceAccentPurple(locale), pink: copy.choiceAccentPink(locale), red: copy.choiceAccentRed(locale),
  orange: copy.choiceAccentOrange(locale), green: copy.choiceAccentGreen(locale), graphite: copy.choiceAccentGraphite(locale),
};
export const schemeNames = { system: copy.onboardingSchemeAuto(locale), light: copy.piecesScheme(locale, { which: 'light' }), dark: copy.piecesScheme(locale, { which: 'dark' }) };
