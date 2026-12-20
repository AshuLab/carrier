import { existsSync, realpathSync } from 'node:fs';
import { dirname, join } from 'node:path';

/**
 * Where better-sqlite3's addon is loaded from (ADR 0108).
 * The executable Bun compiles would extract the copy compiled into it to /tmp at each start, and in the app the hardened runtime refuses that copy (library validation: another Team ID).
 * So build-engine-aot.sh puts the addon beside the executable as sqlite.node (in the app, signed with the app's identity), and it is loaded from there.
 * Under Node better-sqlite3 always finds its own.
 */
export const sqliteBinding: { nativeBinding?: string } = (() => {
  // only Bun's executable: under Node, execPath is node, and a file of that name beside it is none of ours
  if ('bun' in process.versions) {
    const beside = join(dirname(realpathSync(process.execPath)), 'sqlite.node');
    if (existsSync(beside)) return { nativeBinding: beside };
  }
  return {};
})();
