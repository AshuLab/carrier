import { chmodSync, existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, utimesSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { personsEnvironment, shellPath, withoutAppImage } from './environment.ts';
import { installedCarrier } from './program.ts';

let dir: string;
beforeEach(() => void (dir = mkdtempSync(join(tmpdir(), 'desktop-'))));
afterEach(() => rmSync(dir, { recursive: true, force: true }));

/** A shell that does `script` before what it is asked. */
function shell(script: string) {
  const path = join(dir, 'shell');
  writeFileSync(path, `#!/bin/sh\n${script}\nexec /bin/sh -c "$2"\n`);
  chmodSync(path, 0o755);
  return path;
}

test('Carrier runs from a copy made once for each version, and one that fails leaves nothing behind', async () => {
  const [inside, copy] = [join(dir, 'app', 'carrier'), join(dir, 'programs', '1.2.3')];
  await expect(installedCarrier(inside, copy)).rejects.toThrow('ENOENT');
  expect(readdirSync(join(dir, 'programs'))).toEqual([]);
  mkdirSync(inside, { recursive: true });
  writeFileSync(join(inside, 'carrier'), 'one');
  expect(await installedCarrier(inside, copy)).toMatchObject({ command: join(copy, 'carrier'), args: [] });
  rmSync(join(dir, 'app'), { recursive: true });
  await installedCarrier(inside, copy);
  expect(readFileSync(join(copy, 'carrier'), 'utf8')).toBe('one');
  expect(readdirSync(join(dir, 'programs'))).toEqual(['1.2.3']);
});

test('a new copy deletes the older ones but the last', async () => {
  const [inside, programs] = [join(dir, 'carrier'), join(dir, 'programs')];
  mkdirSync(inside);
  for (const [version, at] of [['1.9.0', 1], ['1.10.0', 3], ['1.8.0', 2]] as const) {
    mkdirSync(join(programs, version), { recursive: true });
    utimesSync(join(programs, version), at, at);
  }
  await installedCarrier(inside, join(programs, '1.11.0'));
  expect(readdirSync(programs).toSorted()).toEqual(['1.10.0', '1.11.0']);
});

test('the PATH is the one of the shell, whatever its start files write, then the one there was', async () => {
  const noisy = shell('echo welcome; PATH="/home/me/bin:$PATH"');
  expect(await personsEnvironment({ SHELL: noisy, PATH: '/usr/bin:/bin', HOME: dir })).toEqual({ SHELL: noisy, PATH: '/home/me/bin:/usr/bin:/bin', HOME: dir });
  expect(await personsEnvironment({ SHELL: join(dir, 'none'), PATH: '/bin' })).toMatchObject({ PATH: '/bin' });
});

test('a shell that never ends is not waited for, nor left behind', async () => {
  const mark = join(dir, 'late');
  expect(await shellPath(shell(`sleep 1; touch '${mark}'`), { PATH: '/usr/bin:/bin' }, 200)).toBeUndefined();
  await new Promise((resolve) => setTimeout(resolve, 1200));
  expect(existsSync(mark)).toBe(false);
});

test('what an AppImage adds for itself does not reach the agents', () => {
  const env = { APPDIR: '/tmp/.mount_a', APPIMAGE: '/home/me/Carrier.AppImage', ARGV0: 'x', OWD: '/', PATH: '/tmp/.mount_a:/tmp/.mount_a/usr/sbin:/usr/bin', LD_LIBRARY_PATH: '/tmp/.mount_a/usr/lib:', LANG: 'es', OTHER: '/tmp/.mount_ab' };
  expect(withoutAppImage(env)).toEqual({ PATH: '/usr/bin', LANG: 'es', OTHER: '/tmp/.mount_ab' });
  expect(withoutAppImage({ LD_LIBRARY_PATH: '/opt/x:' })).toEqual({ LD_LIBRARY_PATH: '/opt/x:' });
});
