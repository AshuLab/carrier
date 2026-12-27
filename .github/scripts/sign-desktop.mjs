#!/usr/bin/env node
// Signs the desktop app's installers for Linux (ADR 0119): sign-desktop.mjs <folder> <version> <public key file>
// <folder> is what scripts/build-desktop.sh made: the installers and the list of the release beside them (latest-linux.yml, latest-linux-arm64.yml).
// Each file of a list gets a `signature:` line under its hash, and every one is checked with the public key as the app will do it.
// The private key is read from SPARKLE_PRIVATE_KEY (base64 of the 32-byte seed) and never printed.
import { createPrivateKey, sign } from 'node:crypto';
import { readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { basename, join } from 'node:path';
import { isOurs, sha512Of, signedWords } from '../../desktop/src/update/signature.ts';

const PKCS8_ED25519_SEED = Buffer.from('302e020100300506032b657004220420', 'hex');
const fail = (message) => {
  console.error(`sign-desktop: ${message}`);
  process.exit(1);
};

const [folder, version, keyFile] = process.argv.slice(2);
if (keyFile === undefined) fail('usage: sign-desktop.mjs <folder> <version> <public key file>');
const seed = Buffer.from((process.env.SPARKLE_PRIVATE_KEY ?? '').trim(), 'base64');
if (seed.length !== 32) fail('SPARKLE_PRIVATE_KEY is not the base64 of a 32-byte seed');
const privateKey = createPrivateKey({ key: Buffer.concat([PKCS8_ED25519_SEED, seed]), format: 'der', type: 'pkcs8' });
const publicKey = readFileSync(keyFile, 'utf8').trim();

const lists = readdirSync(folder).filter((name) => /^latest-linux(-arm64)?\.yml$/.test(name));
if (lists.length === 0) fail(`${folder} has no latest-linux.yml nor latest-linux-arm64.yml`);
for (const name of lists) {
  const list = readFileSync(join(folder, name), 'utf8').replace(/^ +signature: .*\n/gm, '');
  if (/^version: (.*)$/m.exec(list)?.[1] !== version) fail(`${name} is not of the version ${version}`);
  const files = [...list.matchAll(/^ +- url: (.+)\n( +)sha512: (.+)\n/gm)];
  if (files.length === 0 || files.length !== list.match(/^ +- url: /gm)?.length) fail(`${name} is not written as expected`);
  let signed = list;
  for (const [entry, url, indent, sha512] of files) {
    if (url !== basename(url)) fail(`${name} names a file that is not beside it: ${url}`);
    if ((await sha512Of(join(folder, url))) !== sha512) fail(`${url} is not the file ${name} says`);
    const signature = sign(null, Buffer.from(signedWords(version, sha512)), privateKey).toString('base64');
    if (isOurs({ version, sha512, signature }, publicKey) === false) fail(`the private key is not the one of ${keyFile}`);
    signed = signed.replace(entry, `${entry}${indent}signature: ${signature}\n`);
    console.log(`signed ${url} ${version}`);
  }
  writeFileSync(join(folder, name), signed);
}
