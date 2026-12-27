import { existsSync } from 'node:fs';
import { cp, mkdir, readdir, rename, rm, stat } from 'node:fs/promises';
import { basename, dirname, join } from 'node:path';
import { personsEnvironment } from './environment.ts';
import type { Program } from './run.ts';

/** The Carrier of this clone, with the `node` of the PATH. */
export const cloneCarrier = (appFolder: string): Program => ({ command: 'node', args: [join(appFolder, '..', 'src', 'terminal', 'cli', 'main.ts')] });

/** Deletes the copies of older versions but the last one: a service that still works may be running from it. */
async function deleteOlder(copy: string) {
  const folder = dirname(copy);
  const others = (await readdir(folder)).filter((name) => name !== basename(copy));
  const dated = await Promise.all(others.map(async (name) => ({ path: join(folder, name), at: (await stat(join(folder, name))).mtimeMs })));
  const [, ...older] = dated.toSorted((one, other) => other.at - one.at);
  await Promise.all(older.map(({ path }) => rm(path, { recursive: true, force: true })));
}

/** The Carrier that came inside the app, run from a copy: the sessions go on when the app ends, and the files of an AppImage go away with it. */
export async function installedCarrier(inside: string, copy: string): Promise<Program> {
  if (existsSync(copy) === false) {
    const making = `${copy}.${process.pid}.tmp`;
    try {
      await mkdir(dirname(copy), { recursive: true, mode: 0o700 });
      await cp(inside, making, { recursive: true });
      await rename(making, copy); // whole or not at all
      await deleteOlder(copy).catch((problem: Error) => process.stderr.write(`carrier: older copies were not deleted: ${problem.message}\n`));
    } finally {
      await rm(making, { recursive: true, force: true });
    }
  }
  return { command: join(copy, 'carrier'), args: [], env: await personsEnvironment() };
}
