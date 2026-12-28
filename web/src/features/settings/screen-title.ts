import { createContext, useContext, useEffect } from 'react';

export type ScreenTitle = { title: string; detail?: string };
export const ScreenTitles = createContext<(title: ScreenTitle | undefined) => void>(() => {});

/** What the header of Settings says while a screen of a page is open, in the place of the page's own name. */
export function useScreenTitle(title: string | undefined, detail?: string) {
  const say = useContext(ScreenTitles);
  useEffect(() => {
    if (title === undefined) return;
    say({ title, detail });
    return () => say(undefined);
  }, [say, title, detail]);
}
