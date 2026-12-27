import { useSyncExternalStore } from 'react';

const isDark = () => document.documentElement.classList.contains('dark');
function follow(told: () => void) {
  const observer = new MutationObserver(told);
  observer.observe(document.documentElement, { attributeFilter: ['class'] });
  return () => observer.disconnect();
}
/** Whether the page is drawn dark now, for what draws its own colors. */
export const useIsDark = () => useSyncExternalStore(follow, isDark);
