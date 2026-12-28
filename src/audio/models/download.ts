import { createHash, type Hash } from 'node:crypto';
import { createReadStream } from 'node:fs';
import http, { type IncomingMessage } from 'node:http';
import https from 'node:https';
import { open, rename, rm, stat } from 'node:fs/promises';
import { AudioRefused } from '../refused.ts';
import type { ModelFile } from './model.ts';

export type Fetching = {
  signal: AbortSignal;
  allowHttp: boolean;
  /** How much of this file is on the disk now. */
  got(bytes: number): void;
};

const STALLED_MS = 30_000;

export const sizeOf = (path: string): Promise<number> => stat(path).then((found) => found.size, () => 0);

const didNotCheck = () => new AudioRefused('audio.didNotCheck', 'What was downloaded is not the file it should be');

/** Brings one file of the catalog to `target`, going on from what `<target>.part` already holds. */
export async function downloadFile(file: ModelFile, target: string, how: Fetching): Promise<void> {
  // only a checked file gets its name, so one of the right size is whole
  if ((await sizeOf(target)) === file.bytes) return how.got(file.bytes);
  const part = `${target}.part`;
  let have = await sizeOf(part);
  if (have > file.bytes) {
    await rm(part);
    have = 0;
  }
  let hash = await hashOf(part, have, how.signal);
  how.got(have);
  if (have < file.bytes) {
    let response = await request(file.url, have, how);
    if (response.statusCode === 416) {
      response.destroy();
      await rm(part, { force: true });
      have = 0;
      response = await request(file.url, have, how);
    }
    const resumes = response.statusCode === 206 && have > 0 && response.headers['content-range']?.startsWith(`bytes ${have}-`) === true;
    if (!resumes) {
      if (response.statusCode !== 200) {
        response.destroy();
        throw new Error(`the server answered ${response.statusCode}`);
      }
      have = 0;
      hash = createHash('sha256');
    }
    const handle = await open(part, resumes ? 'a' : 'w');
    try {
      for await (const chunk of response as AsyncIterable<Buffer>) {
        have += chunk.length;
        if (have > file.bytes) {
          await rm(part);
          throw didNotCheck();
        }
        hash.update(chunk);
        await handle.appendFile(chunk);
        how.got(have);
      }
    } finally {
      await handle.close();
    }
    if (have < file.bytes) throw new Error('the file ended early');
  }
  if (hash.digest('hex') !== file.sha256) {
    await rm(part);
    throw didNotCheck();
  }
  await rename(part, target);
}

async function hashOf(path: string, bytes: number, signal: AbortSignal): Promise<Hash> {
  const hash = createHash('sha256');
  if (bytes > 0) for await (const chunk of createReadStream(path, { signal })) hash.update(chunk as Buffer);
  return hash;
}

/** Over `node:https`: the `fetch` of Node takes these files twenty times slower. */
async function request(url: string, from: number, how: Fetching, redirects = 5): Promise<IncomingMessage> {
  const { protocol } = new URL(url);
  if (protocol !== 'https:' && !how.allowHttp) throw new Error('the address is not https');
  const response = await new Promise<IncomingMessage>((resolve, reject) => {
    const get = protocol === 'https:' ? https.get : http.get;
    const asked = get(url, { signal: how.signal, headers: from > 0 ? { range: `bytes=${from}-` } : {} }, resolve);
    asked.on('error', reject);
    asked.setTimeout(STALLED_MS, () => asked.destroy(new Error('the server stopped answering')));
  }).catch((error: unknown) => {
    how.signal.throwIfAborted();
    // whatever the runtime calls it: nothing answered
    throw new AudioRefused('audio.noConnection', 'No connection', { detail: error instanceof Error ? error.message : String(error) });
  });
  const { location } = response.headers;
  if (location === undefined || response.statusCode! < 300 || response.statusCode! >= 400) return response;
  response.destroy();
  if (redirects === 0) throw new Error('the server redirects without end');
  return request(new URL(location, url).href, from, how, redirects - 1);
}
