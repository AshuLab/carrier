import { createHash } from 'node:crypto';
import { existsSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { createServer } from 'node:http';
import type { AddressInfo } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, test, vi } from 'vitest';
import { diskModelStore, type DiskModels } from './disk-store.ts';
import type { Model, ModelFile } from './model.ts';

const bytes: Record<string, Buffer> = { '/a': Buffer.alloc(4000, 'a'), '/b': Buffer.alloc(300, 'b'), '/vad': Buffer.alloc(100, 'v') };
const ranges: (string | undefined)[] = [];
/** While true, `/a` sends half and hangs. */
let stall = false;

const server = createServer((request, response) => {
  if (request.url === '/moved') return void response.writeHead(302, { location: '/a' }).end();
  if (request.url === '/round') return void response.writeHead(302, { location: '/round' }).end();
  const whole = bytes[request.url!];
  if (whole === undefined) return void response.writeHead(500).end();
  const from = Number(/bytes=(\d+)-/.exec(request.headers.range ?? '')?.[1] ?? 0);
  if (request.url === '/a') ranges.push(request.headers.range);
  response.writeHead(from ? 206 : 200, from ? { 'content-range': `bytes ${from}-${whole.length - 1}/${whole.length}` } : {});
  if (stall && request.url === '/a') response.write(whole.subarray(from, whole.length / 2));
  else response.end(whole.subarray(from));
});
let base: string;
beforeAll(async () => {
  await new Promise<void>((done) => server.listen(0, '127.0.0.1', done));
  base = `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
});
afterAll(() => {
  server.closeAllConnections();
  server.close();
});

let folder: string;
beforeEach(() => {
  folder = mkdtempSync(join(tmpdir(), 'carrier-models-'));
  ranges.length = 0;
  stall = false;
});
afterEach(() => rmSync(folder, { recursive: true, force: true }));

const file = (name: string): ModelFile => ({
  path: `${name}.bin`,
  url: `${base}/${name}`,
  bytes: bytes[`/${name}`]!.length,
  sha256: createHash('sha256').update(bytes[`/${name}`]!).digest('hex'),
});
const model = (id: string, files: ModelFile[]): Model => ({
  id, does: 'hears', engine: 'fake', name: id, maker: 'm', licence: 'l', card: 'c', files, languages: ['es'], detectsLanguage: true, partial: 'chunked', inCalls: true,
});
const storeOf = (over: Partial<DiskModels> = {}) =>
  diskModelStore({ models: [model('one', [file('a'), file('b')])], detector: file('vad'), folder, inUse: () => false, allowHttp: true, ...over });

const state = (store: ReturnType<typeof storeOf>) => store.list()[0]!.state;
const settled = (store: ReturnType<typeof storeOf>, is: string) => vi.waitFor(() => expect(state(store).is).toBe(is));
const partSize = () => (existsSync(join(folder, 'one/a.bin.part')) ? readFileSync(join(folder, 'one/a.bin.part')).length : 0);

describe('the models on the disk', () => {
  test('downloads a model with the detector, and tells of it by hundredths', async () => {
    const store = storeOf();
    const parts: number[] = [];
    store.subscribe(() => {
      const now = state(store);
      if (now.is === 'downloading') parts.push(now.part);
    });
    expect(() => store.folder('one')).toThrow(expect.objectContaining({ code: 'audio.notDownloaded' }));
    store.download('one');
    store.download('one');
    await settled(store, 'ready');
    expect(readFileSync(join(store.folder('one'), 'a.bin'))).toEqual(bytes['/a']);
    expect(store.detector()).toBe(join(folder, 'silero-vad/vad.bin'));
    expect(existsSync(store.detector())).toBe(true);
    expect(ranges).toEqual([undefined]);
    expect(parts).toEqual([...new Set(parts)].sort((a, b) => a - b));
  });

  test('a model that hears is not ready without the detector, and downloading brings only that', async () => {
    const store = storeOf();
    store.download('one');
    await settled(store, 'ready');
    rmSync(join(folder, 'silero-vad'), { recursive: true });
    expect(state(store).is).toBe('absent');
    store.download('one');
    await settled(store, 'ready');
    expect(ranges).toHaveLength(1);
  });

  test('two models share one download of the detector', async () => {
    const store = storeOf({ models: [model('one', [file('a')]), model('two', [file('b')])] });
    store.download('one');
    store.download('two');
    await vi.waitFor(() => expect(store.list().map((each) => each.state.is)).toEqual(['ready', 'ready']));
  });

  test('cancel keeps what came, and the next download goes on from it', async () => {
    stall = true;
    const store = storeOf();
    store.download('one');
    await vi.waitFor(() => expect(partSize()).toBe(2000));
    store.cancel('one');
    expect(state(store).is).toBe('absent');
    stall = false;
    store.download('one');
    await settled(store, 'ready');
    expect(ranges).toEqual([undefined, 'bytes=2000-']);
    expect(readFileSync(join(folder, 'one/a.bin'))).toEqual(bytes['/a']);
  });

  test('a file that does not check is deleted', async () => {
    const store = storeOf({ models: [model('one', [{ ...file('a'), sha256: '0'.repeat(64) }])] });
    store.download('one');
    await settled(store, 'failed');
    expect(state(store)).toMatchObject({ code: 'audio.didNotCheck' });
    expect(partSize()).toBe(0);
    expect(existsSync(join(folder, 'one/a.bin'))).toBe(false);
  });

  test('more bytes than declared are refused', async () => {
    const store = storeOf({ models: [model('one', [{ ...file('a'), bytes: 10 }])] });
    store.download('one');
    await settled(store, 'failed');
    expect(state(store)).toMatchObject({ code: 'audio.didNotCheck' });
  });

  test.each([
    ['no space', { free: async () => 10 }, 'audio.noSpace'],
    ['http', { allowHttp: false }, 'audio.downloadFailed'],
  ])('%s fails', async (_, over, code) => {
    const store = storeOf(over);
    store.download('one');
    await settled(store, 'failed');
    expect(state(store)).toMatchObject({ code });
  });

  test.each([
    ['nothing answers', () => 'http://127.0.0.1:1/a', { is: 'failed', code: 'audio.noConnection' }],
    ['a bad answer', () => `${base}/none`, { is: 'failed', code: 'audio.downloadFailed', params: { detail: 'the server answered 500' } }],
    ['a redirect without end', () => `${base}/round`, { is: 'failed', code: 'audio.downloadFailed' }],
    ['a redirect', () => `${base}/moved`, { is: 'ready' }],
  ])('%s', async (_, url, expected) => {
    const store = storeOf({ models: [model('one', [{ ...file('a'), url: url() }])] });
    store.download('one');
    await settled(store, expected.is);
    expect(state(store)).toMatchObject(expected);
  });

  test('remove refuses a model in use, and otherwise leaves the detector', async () => {
    let used = true;
    const store = storeOf({ inUse: () => used });
    store.download('one');
    await settled(store, 'ready');
    expect(() => store.remove('one')).toThrow(expect.objectContaining({ code: 'audio.modelInUse' }));
    used = false;
    store.remove('one');
    expect(state(store).is).toBe('absent');
    expect(existsSync(join(folder, 'one'))).toBe(false);
    expect(existsSync(store.detector())).toBe(true);
    expect(() => store.remove('../one')).toThrow(expect.objectContaining({ code: 'audio.unknownModel' }));
  });
});
