import type { HostConnection } from '../../../../src/client/host/host.ts';

/** What a session's folder answers. `secret` asks for a file that looks like one, which the host does not give otherwise. */
export function sessionFiles(host: HostConnection, sessionId: string) {
  return {
    askRoot: () => host.ask('sessionRoot', { sessionId }),
    /** What the session changed since it began. */
    askChanges: () => host.ask('sessionChanges', { sessionId }),
    /** One folder, `''` being the session's; `generated` lists the ones that programs make too. */
    askFolder: (path: string, generated = false) => host.ask('sessionFolder', { sessionId, path, ...(generated && { generated }) }),
    askFile: (path: string, secret = false) => host.ask('sessionFile', { sessionId, path, ...(secret && { secret }) }),
    askDiff: (path: string, secret = false) => host.ask('sessionDiff', { sessionId, path, ...(secret && { secret }) }),
    /** The files whose name has these words. */
    search: (query: string) => host.ask('sessionSearch', { sessionId, query }),
    /** Which of the names an agent wrote are files. */
    links: (names: string[]) => host.ask('sessionLinks', { sessionId, names }),
  };
}
export type FileReadings = ReturnType<typeof sessionFiles>;
