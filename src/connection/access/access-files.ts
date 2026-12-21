import { readBlocked } from './devices.ts';
import { serverToken } from './identity.ts';

/**
 * What decides who gets in, kept by the running server: the blocked devices and the token, from the files the commands of this machine write (ADR 0109).
 * The first read throws, so a server never starts without knowing who is kept out. A later one that fails leaves both as they were and says so once, not at each read.
 */
export function accessFiles({ blockedFile, tokenFile, failed }: { blockedFile: string; tokenFile: string; failed: (why: string) => void }) {
  const read = () => ({ blocked: readBlocked(blockedFile), token: serverToken(tokenFile) });
  let current = read();
  let unreadable = '';
  return {
    blocked: () => current.blocked,
    token: () => current.token,
    reread() {
      try {
        current = read();
        unreadable = '';
      } catch (error) {
        const why = error instanceof Error ? error.message : String(error);
        if (why !== unreadable) failed(why);
        unreadable = why;
      }
    },
  };
}
