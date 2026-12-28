import { store } from '../../../src/client/base/store.ts';
import type { PreferencesStore } from '../../../src/client/preferences/preferences.ts';
import { accentOf, lookVariables, sizeVariables, type Scheme } from '../core/preferences/themes.ts';

/** Puts the page in what the person chose: light or dark, or as the system is, the theme, the accent and the sizes. It gives which of the two it is in. */
export function followColorScheme(preferences: PreferencesStore) {
  const system = matchMedia('(prefers-color-scheme: dark)');
  const now = store<{ scheme: Scheme }>({ scheme: 'light' });
  let accent: string | undefined;
  let set: string[] = [];
  const follow = () => {
    const chosen = preferences.state()['appearance.colorScheme'];
    const isDark = chosen === 'system' ? system.matches : chosen === 'dark';
    document.documentElement.classList.toggle('dark', isDark);
    document.documentElement.style.colorScheme = isDark ? 'dark' : 'light';
    const { style } = document.documentElement;
    const variables = { ...lookVariables(preferences.state(), isDark ? 'dark' : 'light', accent), ...sizeVariables(preferences.state()) };
    for (const name of set) style.removeProperty(name);
    for (const [name, value] of Object.entries(variables)) style.setProperty(name, value);
    set = Object.keys(variables);
    document.documentElement.toggleAttribute('data-glass', preferences.state()['appearance.glass']);
    const scheme = isDark ? 'dark' : 'light';
    if (now.state().scheme !== scheme) now.set({ scheme });
  };
  preferences.subscribe(follow);
  system.addEventListener('change', follow);
  follow();
  return {
    ...now,
    /** The accent of the system, once the app around the page says it. */
    setSystemAccent: (color?: string) => {
      accent = accentOf(color);
      follow();
    },
  };
}
