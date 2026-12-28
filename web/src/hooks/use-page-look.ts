import { useSyncExternalStore } from 'react';

const names = ['--background', '--foreground', '--primary'];
const look = () => {
  const style = getComputedStyle(document.documentElement);
  return [document.documentElement.classList.contains('dark') ? 'dark' : 'light', ...names.map((name) => style.getPropertyValue(name).trim())].join('|');
};
function follow(told: () => void) {
  const observer = new MutationObserver(told);
  observer.observe(document.documentElement, { attributeFilter: ['class', 'style'] });
  return () => observer.disconnect();
}
/** The colors the page is drawn in now, for what draws its own: another text when one of them changes. */
export const usePageLook = () => useSyncExternalStore(follow, look);
