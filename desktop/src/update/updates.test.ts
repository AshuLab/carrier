import { createHash, generateKeyPairSync, sign } from 'node:crypto';
import { chmodSync, mkdtempSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { appImage, debPackage, openAfter } from './install.ts';
import { signedWords } from './signature.ts';
import { appUpdates, type Release } from './updates.ts';

let dir: string;
beforeEach(() => void (dir = mkdtempSync(join(tmpdir(), 'update-'))));
afterEach(() => rmSync(dir, { recursive: true, force: true }));

const pair = generateKeyPairSync('ed25519');
const key = Buffer.from(pair.publicKey.export({ format: 'jwk' }).x!, 'base64url').toString('base64');
const releaseOf = (version: string, content: string, signedAs = version): Release => {
  const sha512 = createHash('sha512').update(content).digest('base64');
  return { version, sha512, signature: sign(null, Buffer.from(signedWords(signedAs, sha512)), pair.privateKey).toString('base64') };
};

/** An AppImage called `program` with `old` in it, and a feed that has `release`, which downloads as `content`. */
function open(release: Release | undefined, content = 'new') {
  const [program, file] = [join(dir, 'Carrier.AppImage'), join(dir, 'downloaded')];
  writeFileSync(program, 'old');
  const feed = { check: vi.fn(async () => release), download: vi.fn(async (percent: (done: number) => void) => (percent(40.6), percent(100), writeFileSync(file, content), file)) };
  const [restart, seen, said]: [() => void, unknown[], string[]] = [vi.fn(), [], []];
  const updates = appUpdates({ feed, installer: appImage(program), key, restart, log: (words) => said.push(words), changed: () => seen.push(updates.state()) });
  return { updates, feed, restart, seen, said, file, installed: () => readFileSync(program, 'utf8') };
}

test('a signed release is found, downloaded, and put in the place of this one, which opens again', async () => {
  const { updates, restart, seen, installed } = open(releaseOf('1.2.3', 'new'));
  await updates.install();
  await updates.download(); // nothing was found yet
  await updates.check();
  expect(updates.state()).toMatchObject({ is: 'available', version: '1.2.3' });
  await updates.download();
  await updates.install();
  expect(seen.slice(1)).toEqual([
    { is: 'downloading', version: '1.2.3', percent: 0 }, { is: 'downloading', version: '1.2.3', percent: 40 }, { is: 'downloading', version: '1.2.3', percent: 99 },
    { is: 'ready', version: '1.2.3' }, { is: 'installing', version: '1.2.3' },
  ]);
  expect([installed(), statSync(join(dir, 'Carrier.AppImage')).mode & 0o777]).toEqual(['new', 0o755]);
  expect(restart).toHaveBeenCalledOnce();
  expect(readdirSync(dir).sort()).toEqual(['Carrier.AppImage', 'downloaded']);
});

test.each([
  ['with no signature', { ...releaseOf('1.2.3', 'new'), signature: '' }],
  ['signed by another key', { ...releaseOf('1.2.3', 'new'), signature: sign(null, Buffer.from('x'), generateKeyPairSync('ed25519').privateKey).toString('base64') }],
  ['that is an older one with a new number', releaseOf('1.2.3', 'new', '1.0.0')],
])('a release %s is not offered', async (_name, release) => {
  const { updates, feed, said } = open(release);
  await updates.check();
  expect(updates.state()).toMatchObject({ is: 'none', isUnchecked: true });
  await updates.download();
  expect(feed.download).not.toHaveBeenCalled();
  expect(said).toEqual(['the release 1.2.3 is not signed with the update key']);
});

test('a file that is not the signed one is not installed, now or at quit, and can be downloaded again', async () => {
  const { updates, restart, file, installed } = open(releaseOf('1.2.3', 'new'));
  await updates.check();
  await updates.download();
  writeFileSync(file, 'other');
  await updates.atQuit();
  await updates.install();
  expect([updates.state(), installed()]).toEqual([{ is: 'failed', version: '1.2.3' }, 'old']);
  expect(restart).not.toHaveBeenCalled();
  await updates.download();
  expect(updates.state().is).toBe('ready');
  await updates.atQuit();
  expect(installed()).toBe('new');
});

test('the package asks for the password, and one that is refused waits', async () => {
  const ask = join(dir, 'ask');
  const answers = (code: number) => (writeFileSync(ask, `#!/bin/sh\necho "$@" > '${join(dir, 'asked')}'\necho 'E: broken' >&2\nexit ${code}\n`), chmodSync(ask, 0o755));
  const deb = debPackage('/opt/Carrier/carrier-desktop', ask);
  answers(0);
  expect(await deb.install('/tmp/a b.deb')).toBe(true);
  expect(readFileSync(join(dir, 'asked'), 'utf8')).toBe('apt-get install -y /tmp/a b.deb\n');
  answers(126);
  expect(await deb.install('/tmp/a.deb')).toBe(false);
  answers(100);
  await expect(deb.install('/tmp/a.deb')).rejects.toThrow('E: broken');
  await expect(debPackage('', join(dir, 'none')).install('/tmp/a.deb')).rejects.toThrow('ENOENT');
});

test('the new one opens only when this one has ended', async () => {
  const [program, mark] = [join(dir, 'it is new'), join(dir, 'opened')];
  writeFileSync(program, `#!/bin/sh\ntouch '${mark}'\n`);
  chmodSync(program, 0o755);
  const { spawn } = await import('node:child_process');
  const old = spawn('/bin/sleep', ['0.5']);
  openAfter(old.pid!, program);
  await new Promise((resolve) => setTimeout(resolve, 250));
  expect(readdirSync(dir)).not.toContain('opened');
  await vi.waitFor(() => expect(readdirSync(dir)).toContain('opened'), 3000);
});
