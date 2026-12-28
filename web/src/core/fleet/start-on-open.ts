import { remember } from '../base/memory.ts';
import { canStartFleet, type Standing } from './standing.ts';

const LOOKED = 'carrier.lookedAtFleet';
type Opening = {
  /** Lasts as long as the window, which is not opened again when its page is. */
  tab: Pick<Storage, 'getItem' | 'setItem'>;
  wants: () => boolean;
  start: () => void;
};

/** Starts Fleet when the app opens and finds it stopped, if the person wants that. It is decided once, with the first thing known of it: one the person stops later stays so. */
export function startOnOpen({ tab, wants, start }: Opening) {
  return ({ is, standing, isRead }: { is: 'connecting' | 'stopped' | 'starting' | 'running' | 'otherVersion'; standing: Standing; /** What it lacks is known. */ isRead: boolean }): void => {
    if (tab.getItem(LOOKED) !== null || is === 'connecting' || (is === 'stopped' && (isRead === false || standing.is === 'unknown'))) return;
    remember(tab, LOOKED, '1');
    if (is === 'stopped' && canStartFleet(standing) && wants()) start();
  };
}
