import { createHash, createPublicKey, verify } from 'node:crypto';
import { createReadStream } from 'node:fs';
import { pipeline } from 'node:stream/promises';

/** What is signed of a release's file: its version too, so an older signed file cannot be given as a new one. The release signs the same words (`.github/scripts/sign-desktop.mjs`). */
export const signedWords = (version: string, sha512: string) => `carrier-desktop ${version} ${sha512}`;

/** Whether the update key signed this file. `key` is the public half as the repository has it, 32 bytes in base64; `sha512` is in base64 too. */
export function isOurs({ version, sha512, signature }: { version: string; sha512: string; signature: string }, key: string): boolean {
  const publicKey = createPublicKey({ key: { kty: 'OKP', crv: 'Ed25519', x: Buffer.from(key, 'base64').toString('base64url') }, format: 'jwk' });
  return verify(null, Buffer.from(signedWords(version, sha512)), publicKey, Buffer.from(signature, 'base64'));
}

export async function sha512Of(path: string): Promise<string> {
  const hash = createHash('sha512');
  await pipeline(createReadStream(path), hash);
  return hash.digest('base64');
}
