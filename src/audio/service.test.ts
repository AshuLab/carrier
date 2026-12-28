import { expect, test } from 'vitest';
import { FakeClock } from '../orchestration/fake.ts';
import { fakeDetector, fakeEngine, FakeStore } from './fake.ts';
import { encodeSound } from './pcm.ts';
import { AudioRefused } from './refused.ts';
import type { AudioNotice } from './replies.ts';
import type { AudioRequest } from './requests.ts';
import { audioService } from './service.ts';

const settled = () => new Promise((resolve) => setImmediate(resolve));
const speech = encodeSound(new Float32Array(8000).fill(0.1));

function setUp() {
  const fakes = fakeEngine();
  const store = new FakeStore();
  const clock = new FakeClock();
  const service = audioService({ store, engines: fakes.engines, detectorFrom: fakeDetector, clock });
  const client = () => {
    const notices: AudioNotice[] = [];
    const connection = service.connect((notice) => notices.push(notice));
    let id = 0;
    return { notices, close: connection.close, ask: (request: Record<string, unknown>) => connection.handle({ id: ++id, ...request } as Exclude<AudioRequest, { cmd: 'stop' }>) };
  };
  return { ...fakes, store, clock, service, client };
}

const listen = { cmd: 'listen', stream: 's', model: 'parakeet-ultra', language: null, how: 'dictation' };
const speak = { cmd: 'speak', utterance: 'u', model: 'supertonic-3', voice: 'f1', language: 'es', text: 'hola' };
const code = (promise: Promise<unknown>) => promise.then(() => 'ok', (error: AudioRefused) => error.code);

test('a dictation hears what was sent before its model loaded, and the model is shared and let go five minutes after', async () => {
  const { client, service, loads, ear, clock } = setUp();
  const one = client();
  const listening = one.ask(listen);
  const heard = one.ask({ cmd: 'hear', stream: 's', sound: speech });
  const finished = one.ask({ cmd: 'finish', stream: 's' });
  await Promise.all([listening, heard, finished]);
  await settled();
  expect(one.notices.filter((notice) => notice.event === 'heard').map((notice) => notice.heard.is)).toEqual(['final', 'ended']);
  expect(service.inUse('parakeet-ultra')).toBe(false);
  await one.ask(listen);
  expect(loads).toEqual(['parakeet-ultra']);
  expect(service.inUse('parakeet-ultra')).toBe(true);
  one.close();
  await clock.advance(5 * 60_000);
  await settled();
  expect(ear.released).toBe(true);
});

test('a prepared model stays loaded while its client is connected, or until it prepares another of its kind', async () => {
  const { client, clock, loads } = setUp();
  const one = client();
  const prepare = async (model: string) => {
    await one.ask({ cmd: 'prepare', model });
    await clock.advance(6 * 60_000);
    await settled();
  };
  await prepare('parakeet-ultra');
  await prepare('parakeet-ultra');
  expect(loads).toEqual(['parakeet-ultra']);
  await prepare('parakeet-tdt-v3');
  await prepare('parakeet-ultra');
  expect(loads).toEqual(['parakeet-ultra', 'parakeet-tdt-v3', 'parakeet-ultra']);
  one.close();
  await clock.advance(6 * 60_000);
  await settled();
  await client().ask({ cmd: 'prepare', model: 'parakeet-ultra' });
  expect(loads).toHaveLength(4);
});

test('what it refuses', async () => {
  const { client, store } = setUp();
  const one = client();
  expect(await code(one.ask({ cmd: 'hear', stream: 'x', sound: speech }))).toBe('audio.unknownStream');
  expect(await code(one.ask({ ...listen, model: 'supertonic-3' }))).toBe('audio.wrongModel');
  expect(await code(one.ask({ ...listen, model: 'whisper-turbo', how: 'call' }))).toBe('audio.wrongModel');
  expect(await code(one.ask({ ...speak, voice: 'nobody' }))).toBe('audio.unknownVoice');
  await one.ask(listen);
  expect(await code(one.ask(listen))).toBe('audio.streamTaken');
  store.states['parakeet-tdt-v3'] = { is: 'absent' };
  expect(await code(one.ask({ ...listen, stream: 't', model: 'parakeet-tdt-v3' }))).toBe('audio.notDownloaded');
  expect(await code(one.ask({ cmd: 'finish', stream: 't' }))).toBe('audio.unknownStream');
});

test('speech comes in pieces of at most half a second, in order, to its owner only', async () => {
  const { client, mouth } = setUp();
  const one = client();
  const other = client();
  const made = await Promise.all([one.ask(speak), one.ask({ ...speak, utterance: 'v', text: 'adios' })]);
  expect(made).toEqual([{ made: true }, { made: true }]);
  expect(mouth.said).toEqual(['hola', 'adios']);
  const sounds = one.notices.flatMap((notice) => (notice.event === 'sound' ? [[notice.utterance, Buffer.from(notice.sound, 'base64').length / 2]] : []));
  expect(sounds).toEqual([['u', 500], ['u', 500], ['u', 200], ['v', 500], ['v', 500], ['v', 200]]);
  expect(other.notices.filter((notice) => notice.event === 'sound')).toEqual([]);
});

test('hush answers one that waits its turn at once and it is never said; a disconnect ends the rest', async () => {
  const { client, mouth } = setUp();
  let go!: () => void;
  mouth.gate = new Promise((resolve) => (go = resolve));
  const one = client();
  const first = one.ask(speak);
  const second = one.ask({ ...speak, utterance: 'v', text: 'adios' });
  await settled();
  await one.ask({ cmd: 'hush', utterance: 'v' });
  expect(await second).toEqual({ made: false });
  one.close();
  expect(await first).toEqual({ made: false });
  go();
  await settled();
  expect(mouth.said).toEqual(['hola']);
  expect(one.notices.filter((notice) => notice.event === 'sound')).toEqual([]);
});

test('every client is told of the models', async () => {
  const { client } = setUp();
  const one = client();
  const other = client();
  await one.ask({ cmd: 'download', model: 'whisper-turbo' });
  for (const each of [one, other]) expect(each.notices.at(-1)?.event).toBe('models');
});

test('a model that did not load may be asked again', async () => {
  const { client, engines } = setUp();
  const load = engines.sherpa.ear;
  engines.sherpa.ear = async () => Promise.reject(new Error('bad file'));
  const one = client();
  expect(await code(one.ask({ cmd: 'prepare', model: 'parakeet-ultra' }))).toBe('audio.couldNotLoad');
  engines.sherpa.ear = load;
  expect(await code(one.ask({ cmd: 'prepare', model: 'parakeet-ultra' }))).toBe('ok');
});
