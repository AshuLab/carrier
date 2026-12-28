// What this client keeps of its hosts to open fast and to read with no connection: the lists and the end of each conversation. The hosts have it all, so any of
// it can go: over the limit, the ones used longest ago.

export type CopyFacts = { /** Its host and its name in it. */ key: string; host: string; bytes: number; usedAt: number };
/** Where the copies are kept. */
export type CopyFiles = { read(key: string): Promise<string | undefined>; write(facts: CopyFacts, text: string): Promise<void>; remove(keys: string[]): Promise<void>; list(): Promise<CopyFacts[]> };

/** The sizes a person can choose, in MB; the ones of the Mac app. */
export const copyLimits = [500, 1000, 2000, 5000];
export const chosenLimit = (stored: number) => (copyLimits.includes(stored) ? stored : 1000);

export function offlineCopies(files: CopyFiles, limitMb: () => number) {
  let last: Promise<unknown> = Promise.resolve();
  /** One after another, and one that fails (no room, a private window) stops nothing: it is only a copy. */
  const inTurn = (act: () => Promise<unknown>) => (last = last.then(act).catch(() => {}));
  const trim = async () => {
    const all = (await files.list()).toSorted((a, b) => a.usedAt - b.usedAt);
    let over = all.reduce((sum, { bytes }) => sum + bytes, 0) - chosenLimit(limitMb()) * 1_000_000;
    const gone: string[] = [];
    for (const { key, bytes } of all.slice(0, -1)) { // the last one can be on screen
      if (over <= 0) break;
      gone.push(key);
      over -= bytes;
    }
    if (gone.length > 0) await files.remove(gone);
  };
  const removeWhere = (goes: (facts: CopyFacts) => boolean) => inTurn(async () => files.remove((await files.list()).filter(goes).map(({ key }) => key)));
  return {
    of: (host: string) => ({
      read: async <Value>(name: string): Promise<Value | undefined> => {
        try {
          const text = await files.read(`${host}/${name}`);
          return text === undefined ? undefined : (JSON.parse(text) as Value);
        } catch {
          return undefined;
        }
      },
      write: (name: string, value: unknown) => void inTurn(async () => {
        const text = JSON.stringify(value);
        await files.write({ key: `${host}/${name}`, host, bytes: text.length, usedAt: Date.now() }, text);
        await trim();
      }),
      /** Drops the ones that are not of these names. */
      keepOnly: (names: Set<string>) => void removeWhere(({ key, host: its }) => its === host && names.has(key.slice(host.length + 1)) === false),
      drop: () => void removeWhere(({ host: its }) => its === host),
    }),
    /** What they take, in bytes, once what was asked before is done. */
    size: async () => {
      await last;
      return (await files.list().catch(() => [])).reduce((sum, { bytes }) => sum + bytes, 0);
    },
    trim: () => inTurn(trim),
    clear: () => removeWhere(() => true),
  };
}
export type OfflineCopies = ReturnType<typeof offlineCopies>;
export type HostCopies = ReturnType<OfflineCopies['of']>;
