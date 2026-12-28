import { z } from 'zod';
import type { DesktopUpdate } from '../../../web/src/platform/desktop-bridge.ts';
import type { AppUpdates } from './updates.ts';

const REPOSITORY = 'AshuLab/carrier';
const MOST_MS = 15_000;
const latest = z.object({ tag_name: z.string().regex(/^v\d+\.\d+\.\d+$/), published_at: z.string().max(100), assets: z.array(z.object({ name: z.string() })) });

const isNewer = (one: string, other: string) => one.localeCompare(other, 'en', { numeric: true }) > 0;
/** The disk image of a release, by the name `.github/workflows/release.yml` gives it. */
export const imageOf = (version: string, arch: string) => `Carrier-Desktop-${version}${arch === 'x64' ? '-intel' : ''}.dmg`;

type Parts = { version: string; arch: string; open: (address: string) => void; changed: () => void; log: (words: string) => void; get?: typeof fetch };

/** The updates of the app on a Mac: it says there is a release and downloads it in the browser, and the person puts it in place. */
export function pageUpdates({ version, arch, open, changed, log, get = fetch }: Parts): AppUpdates {
  let state: DesktopUpdate = { is: 'none', isByHand: true };
  const set = (next: DesktopUpdate) => {
    state = next;
    changed();
  };
  const nothing = async () => {};
  return {
    state: () => state,
    check: async () => {
      try {
        const answer = await get(`https://api.github.com/repos/${REPOSITORY}/releases/latest`, { signal: AbortSignal.timeout(MOST_MS) });
        if (answer.ok === false) throw new Error(`GitHub answered ${answer.status}`);
        const { tag_name, published_at: date, assets } = latest.parse(await answer.json());
        const found = tag_name.slice(1);
        const isOffered = isNewer(found, version) && assets.some(({ name }) => name === imageOf(found, arch));
        set({ ...(isOffered ? { is: 'available', version: found, date } : { is: 'none' }), checkedAt: Date.now(), isByHand: true });
      } catch (error) {
        log(error instanceof Error ? error.message : String(error));
        set({ is: 'none', checkedAt: Date.now(), isUnchecked: true, isByHand: true });
      }
    },
    download: async () => {
      if (state.is === 'available') open(`https://github.com/${REPOSITORY}/releases/download/v${state.version}/${imageOf(state.version, arch)}`);
    },
    install: nothing,
    atQuit: nothing,
  };
}
