import { spawnSync } from 'node:child_process';
import { createHash, generateKeyPairSync } from 'node:crypto';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { isOurs } from './signature.ts';

const script = join(import.meta.dirname, '..', '..', '..', '.github', 'scripts', 'sign-desktop.mjs');
const { publicKey, privateKey } = generateKeyPairSync('ed25519');
const [half, seed] = [publicKey.export({ format: 'jwk' }).x!, privateKey.export({ format: 'jwk' }).d!].map((part) => Buffer.from(part, 'base64url').toString('base64')) as [string, string];
const hashOf = (content: string) => createHash('sha512').update(content).digest('base64');
const files = ['Carrier-x86_64.AppImage', 'Carrier-1.2.3-amd64.deb'];
let dir: string;
beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), 'sign-'));
  for (const name of files) writeFileSync(join(dir, name), name);
  writeFileSync(join(dir, 'update-key.pub'), `${half}\n`);
  const entries = files.map((name) => `  - url: ${name}\n    sha512: ${hashOf(name)}\n    size: 23\n`).join('');
  writeFileSync(join(dir, 'latest-linux.yml'), `version: 1.2.3\nfiles:\n${entries}path: ${files[0]}\nsha512: ${hashOf(files[0]!)}\nreleaseDate: '2026-12-26T00:00:00.000Z'\n`);
});
afterEach(() => rmSync(dir, { recursive: true, force: true }));

const run = (version = '1.2.3', key = seed) => spawnSync(process.execPath, [script, dir, version, join(dir, 'update-key.pub')], { encoding: 'utf8', env: { ...process.env, SPARKLE_PRIVATE_KEY: key } });
const list = () => readFileSync(join(dir, 'latest-linux.yml'), 'utf8');

test('every file of the list gets a signature the app takes, and signing again changes nothing', () => {
  expect(run()).toMatchObject({ status: 0 });
  const signed = list();
  const signatures = [...signed.matchAll(/^    signature: (.+)$/gm)].map(([, signature]) => signature!);
  expect(files.map((name, index) => isOurs({ version: '1.2.3', sha512: hashOf(name), signature: signatures[index]! }, half))).toEqual([true, true]);
  run();
  expect(list()).toBe(signed);
});

test('another version, another key or a file that changed is not signed', () => {
  const before = list();
  const other = Buffer.alloc(32, 7).toString('base64');
  expect([run('1.2.4').status, run('1.2.3', other).status, run('1.2.3', '').status]).toEqual([1, 1, 1]);
  expect(run('1.2.3', other).stderr).not.toContain(other);
  writeFileSync(join(dir, files[1]!), 'changed');
  expect(run().status).toBe(1);
  expect(list()).toBe(before);
});
