import type { PreferencesStore } from '../core/preferences/preferences.ts';
import { lookVariables } from '../core/preferences/themes.ts';

/** Light or dark, as the person chose or as the system is, in the theme and with the accent they chose. */
export function followColorScheme(preferences: PreferencesStore) {
  const system = matchMedia('(prefers-color-scheme: dark)');
  let set: string[] = [];
  const follow = () => {
    const chosen = preferences.state()['appearance.colorScheme'];
    const isDark = chosen === 'system' ? system.matches : chosen === 'dark';
    document.documentElement.classList.toggle('dark', isDark);
    document.documentElement.style.colorScheme = isDark ? 'dark' : 'light';
    const { style } = document.documentElement;
    const variables = lookVariables(preferences.state(), isDark ? 'dark' : 'light');
    for (const name of set) style.removeProperty(name);
    for (const [name, value] of Object.entries(variables)) style.setProperty(name, value);
    set = Object.keys(variables);
  };
  preferences.subscribe(follow);
  system.addEventListener('change', follow);
  follow();
}
