import { AppImageUpdater, DebUpdater } from 'electron-updater';
import { z } from 'zod';
import type { Feed, Release } from './updates.ts';

/** The list of a release is written by whoever publishes it, so it is checked like anything from outside. */
const list = z.object({
  version: z.string().regex(/^\d+\.\d+\.\d+$/),
  releaseDate: z.string().max(100).optional(),
  files: z.array(z.object({ url: z.string(), sha512: z.string(), signature: z.string().optional() })),
});

/** The releases on GitHub, where `electron-builder.ts` says; electron-updater reads the list, compares the versions and downloads what changed. The rest is done here (ADR 0119). */
export function githubFeed(kind: 'AppImage' | 'deb'): Feed {
  const updater = kind === 'deb' ? new DebUpdater() : new AppImageUpdater();
  Object.assign(updater, { autoDownload: false, autoInstallOnAppQuit: false, logger: null });
  updater.on('error', () => {}); // each call says it too
  return {
    check: async (): Promise<Release | undefined> => {
      const found = await updater.checkForUpdates();
      if (found?.isUpdateAvailable !== true) return undefined;
      const { version, releaseDate: date, files } = list.parse(found.updateInfo);
      const file = files.find(({ url }) => url.endsWith(`.${kind}`));
      if (file === undefined) throw new Error(`the release ${version} has no ${kind}`);
      return { version, date, sha512: file.sha512, signature: file.signature ?? '' };
    },
    download: async (percent) => {
      const tell = (progress: { percent: number }) => percent(progress.percent);
      updater.on('download-progress', tell);
      try {
        return (await updater.downloadUpdate())[0]!;
      } finally {
        updater.off('download-progress', tell);
      }
    },
  };
}
