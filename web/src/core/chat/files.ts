import type { HostConnection } from '../host/host.ts';
import { resource } from '../base/resource.ts';

/**
 * What a session's folder holds. Each reading is started and stopped by what shows it, and read again when the host says that something in the folder changed.
 * `secret` asks for a file that looks like one, which the host does not give otherwise.
 */
export function sessionFiles(host: HostConnection, sessionId: string) {
  const follow = (read: () => void) => host.follow(`files:${sessionId}`, read);
  return {
    root: resource(follow, () => host.ask('sessionRoot', { sessionId })),
    /** What the session changed since it began. */
    changes: resource(follow, () => host.ask('sessionChanges', { sessionId })),
    /** One folder, `''` being the session's; `generated` lists the ones that programs make too. */
    folder: (path: string, generated = false) => resource(follow, () => host.ask('sessionFolder', { sessionId, path, ...(generated && { generated }) })),
    file: (path: string, secret = false) => resource(follow, () => host.ask('sessionFile', { sessionId, path, ...(secret && { secret }) })),
    diff: (path: string, secret = false) => resource(follow, () => host.ask('sessionDiff', { sessionId, path, ...(secret && { secret }) })),
    /** The files whose name has these words. */
    search: (query: string) => host.ask('sessionSearch', { sessionId, query }),
    /** Which of the names an agent wrote are files of the folder. */
    links: (names: string[]) => host.ask('sessionLinks', { sessionId, names }),
  };
}
