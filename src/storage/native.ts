import { existsSync, realpathSync } from 'node:fs';
import { dirname, join } from 'node:path';

/**
 * Where better-sqlite3's addon is loaded from (ADR 0108).
 * The executable Bun compiles would extract the copy compiled into it to /tmp at each start, and in the app the hardened runtime refuses that copy (library validation: another Team ID).
 * So build-engine-aot.sh puts the addon beside the executable as sqlite.node (in the app, signed with the app's identity), and it is loaded from there.
 * Under Node there is no such file beside node, and better-sqlite3 finds its own.
 */
export const sqliteBinding: { nativeBinding?: string } = (() => {
  const beside = join(dirname(realpathSync(process.execPath)), 'sqlite.node');
  return existsSync(beside) ? { nativeBinding: beside } : {};
})();
