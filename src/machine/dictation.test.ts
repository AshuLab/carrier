import { mkdtempSync, readFileSync, rmSync, statSync, utimesSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:http';
import type { AddressInfo } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { localCleanup } from './cleanup.ts';
import { dictationsFile, type DictationEntry } from './dictations.ts';

let dir: string;
beforeEach(() => void (dir = mkdtempSync(join(tmpdir(), 'dictation-'))));
afterEach(() => rmSync(dir, { recursive: true, force: true }));

const at = new Date(2026, 11, 25, 9, 30);
const dictated = (more: Partial<DictationEntry> = {}) => ({ started: at.toISOString(), text: 'uno dos tres', model: 'm', audio: 2, transcription: 0.1, outcome: 'pasted' as const, ...more });

test('a dictation is kept and counted; not keeping its text or deleting it changes no counter', () => {
  const paths = { history: join(dir, 'web', 'h.jsonl'), statistics: join(dir, 'web', 's.json'), audio: join(dir, 'web', 'audio') };
  const file = dictationsFile(paths);
  file.record({ dictation: dictated(), keep: true });
  file.record({ dictation: dictated({ audio: 5 }), keep: false });
  file.record({ dictation: dictated({ outcome: 'cancelled', started: new Date(at.getTime() + 1000).toISOString() }), keep: true });
  file.record({ dictation: dictated({ text: ' ' }), keep: true });
  const counts = [{ day: '2026-12-25', hour: 9, model: 'm', dictations: 2, words: 6, seconds: 7, longest: 5 }];
  expect(file.read()).toMatchObject({ entries: [{ outcome: 'cancelled' }, { outcome: 'pasted' }], counts });
  expect([paths.history, paths.statistics].map((path) => statSync(path).mode & 0o777)).toEqual([0o600, 0o600]);

  writeFileSync(paths.history, `${readFileSync(paths.history, 'utf8')}{"id": cut`);
  file.record({ dictation: dictated({ outcome: 'failed', started: at.toISOString() }), keep: true });
  expect(file.read().entries).toHaveLength(3);
  file.remove(file.read().entries.find(({ outcome }) => outcome === 'failed')!.id);
  file.remove(file.read().entries[0]!.id);
  expect(file.read()).toMatchObject({ entries: [{ outcome: 'pasted' }], counts });
  expect(readFileSync(paths.history, 'utf8')).not.toContain('cut');
  file.resetStatistics();
  expect(file.read()).toMatchObject({ entries: [{ outcome: 'pasted' }], counts: [] });
});

test('a recording is a WAV that grows, is read in pieces, and goes with its text or when it is old', () => {
  const folder = join(dir, 'web', 'audio');
  const file = dictationsFile({ history: join(dir, 'web', 'h.jsonl'), statistics: join(dir, 'web', 's.json'), audio: folder });
  expect([file.record({ dictation: dictated(), keep: false }), file.record({ dictation: dictated({ text: '' }), keep: true })]).toEqual([{}, {}]);
  const [first, second] = [file.record({ dictation: dictated(), keep: true }).dictationId!, file.record({ dictation: dictated(), keep: true }).dictationId!];
  const sound = Buffer.from([1, 2, 3, 4, 5, 6]);
  file.addAudio(first, [sound.subarray(0, 2).toString('base64'), sound.subarray(2, 4).toString('base64')]);
  file.addAudio(first, [sound.subarray(4).toString('base64')]);
  const wav = readFileSync(join(folder, `${first}.wav`));
  expect([wav.toString('latin1', 0, 4), wav.readUInt32LE(4), wav.readUInt32LE(24), wav.readUInt32LE(40), wav.subarray(44)]).toEqual(['RIFF', 42, 16_000, 6, sound]);
  expect(statSync(join(folder, `${first}.wav`)).mode & 0o777).toBe(0o600);
  expect([file.readAudio(first, 0), file.readAudio(first, 4), file.readAudio(first, 6)]).toEqual([{ sound: 'AQIDBAUG', bytes: 6 }, { sound: 'BQY=', bytes: 6 }, { sound: '', bytes: 6 }]);
  expect(() => file.readAudio(second, 0)).toThrow('no recording');
  expect(() => file.addAudio('0b4f6c7e-1111-4222-8333-444455556666', ['AQI='])).toThrow('not in the history');
  expect(file.read()).toMatchObject({ audio: { files: 1, bytes: 50 } });
  expect(Object.fromEntries(file.read().entries.map(({ id, hasAudio }) => [id, hasAudio]))).toEqual({ [first]: true, [second]: false });

  file.addAudio(second, ['AQI=']);
  const old = Date.now() / 1000 - 8 * 86_400;
  utimesSync(join(folder, `${second}.wav`), old, old);
  file.clearAudio(7);
  expect(file.read().entries.filter(({ hasAudio }) => hasAudio).map(({ id }) => id)).toEqual([first]);
  file.remove(first);
  expect(file.read()).toMatchObject({ entries: [{ id: second }], audio: { files: 0 } });
});

test('a cleanup is asked of the server of this machine, and says why there is none', async () => {
  let reply: [number, string] = [200, ''];
  const asked: string[] = [];
  const server = createServer((request, response) => {
    let body = '';
    request.on('data', (chunk) => (body += chunk)).on('end', () => {
      asked.push(`${request.url} ${body}`);
      response.writeHead(reply[0], reply[0] === 302 ? { Location: 'http://127.0.0.1:1/' } : {}).end(reply[1]);
    });
  });
  await new Promise<void>((done) => server.listen(0, '127.0.0.1', done));
  try {
    const base = `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
    const cleanup = localCleanup({ lmStudio: base, ollama: 'http://127.0.0.1:1' });
    const run = (service: 'lmStudio' | 'ollama' = 'lmStudio') => cleanup.run({ server: service, model: 'small', prompt: 'fix', text: 'eh hola' });
    reply = [200, '{"data":[{"id":"small"}]}'];
    expect(await cleanup.models('lmStudio')).toEqual(['small']);
    reply = [200, '{"choices":[{"message":{"content":" Hola. "}}]}'];
    expect(await run()).toBe('Hola.');
    expect(asked.at(-1)).toBe('/v1/chat/completions {"model":"small","messages":[{"role":"system","content":"fix"},{"role":"user","content":"eh hola"}],"stream":false}');
    for (const [answer, code] of [[[404, ''], 'noModel'], [[500, ''], 'status'], [[200, 'eh hola'], 'badReply'], [[200, '{"choices":[{"message":{"content":" "}}]}'], 'empty'], [[302, ''], 'serverDown']] as const) {
      reply = [...answer];
      await expect(run(), code).rejects.toMatchObject({ code: `cleanup.${code}` });
    }
    await expect(run('ollama')).rejects.toMatchObject({ code: 'cleanup.serverDown' });
  } finally {
    server.close();
  }
});
