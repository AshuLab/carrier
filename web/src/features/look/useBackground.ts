import { useSyncExternalStore } from 'react';
import { backgroundLook } from '../../core/preferences/background.ts';
import type { Background } from '../../core/preferences/background-store.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { useScheme } from './LookChoices.tsx';

const LESS = '(prefers-reduced-transparency: reduce)';
/** The person asked the system for less of what is seen through. */
export const useReducedTransparency = () =>
  useSyncExternalStore((changed) => {
    const system = matchMedia(LESS);
    system.addEventListener('change', changed);
    return () => system.removeEventListener('change', changed);
  }, () => matchMedia(LESS).matches);

/** The picture behind the window and how it is drawn. */
export function useBackground(background: Background, preferences: PreferencesStore) {
  const { shown, refused } = useSyncExternalStore(background.subscribe, background.state);
  const chosen = useSyncExternalStore(preferences.subscribe, preferences.state);
  const scheme = useScheme(preferences);
  const isReduced = useReducedTransparency();
  return { shown, refused, scheme, look: backgroundLook(chosen, shown?.legibility, scheme), isReduced, isDrawn: shown !== undefined && isReduced === false };
}
