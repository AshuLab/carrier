import { createHash, randomBytes, timingSafeEqual } from 'node:crypto';

const CODE_MS = 2 * 60_000;

const secret = () => randomBytes(32).toString('hex');
const digest = (value: string) => createHash('sha256').update(value).digest();
const same = (shown: string, real: string) => timingSafeEqual(digest(shown), digest(real));

/**
 * Who may use the web connection of one run of `carrier web`. Everything is made at the start and lives in memory only, so ending the run ends every access (the desktop app gives its own token, `attached.ts`):
 * the `token` a page shows on each connection, the one-use codes a page changes for it, and the `key` another `carrier web` shows to ask for a code (the one secret that is also in a file, user-only).
 */
export function webAccess(now: () => number = Date.now, token = secret()) {
  const key = secret();
  const codes = new Map<string, number>(); // each code and when it expires
  return {
    key,
    newCode: () => {
      for (const [code, expires] of codes) if (expires <= now()) codes.delete(code);
      const code = secret();
      codes.set(code, now() + CODE_MS);
      return code;
    },
    /** The token for a code that was not used and has not expired; the code is spent. */
    redeem: (code: string): string | null => {
      const expires = codes.get(code);
      codes.delete(code);
      return expires !== undefined && expires > now() ? token : null;
    },
    isToken: (shown: string) => same(shown, token),
    isKey: (shown: string) => same(shown, key),
  };
}
export type WebAccess = ReturnType<typeof webAccess>;
