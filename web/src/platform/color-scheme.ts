import type { PreferencesStore } from '../core/preferences/preferences.ts';

/** Light or dark, as the person chose or as the system is. */
export function followColorScheme(preferences: PreferencesStore) {
  const system = matchMedia('(prefers-color-scheme: dark)');
  const follow = () => {
    const chosen = preferences.state()['appearance.colorScheme'];
    const isDark = chosen === 'system' ? system.matches : chosen === 'dark';
    document.documentElement.classList.toggle('dark', isDark);
    document.documentElement.style.colorScheme = isDark ? 'dark' : 'light';
  };
  preferences.subscribe(follow);
  system.addEventListener('change', follow);
  follow();
}
