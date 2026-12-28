import type { ModelStatus } from '../../connection/protocol.ts';
import { fakeService, settled } from '../base/fake.ts';
import { audioClient } from './client.ts';
import type { Microphone, Speaker } from './devices.ts';

// The audio core, a microphone and a speaker that a test plays by hand: nothing sounds and nothing listens.

export const model = (id: string, does: 'hears' | 'speaks', is: 'ready' | 'absent' = 'ready') =>
  ({
    id, does, name: id, bytes: 2_500_000, state: { is }, inUse: false, languages: ['es', 'en'], maker: '', licence: '', card: '',
    ...(does === 'hears' ? { detectsLanguage: true, partial: 'chunked', inCalls: true } : { voices: [{ id: 'f1', name: 'Sarah', female: true, trait: 'mellow' }, { id: 'm1', name: 'Alex', female: false, trait: 'dynamic' }] }),
  }) as ModelStatus;

export function fakeAudio() {
  const service = fakeService();
  const client = audioClient(service.open);
  const up = () => service.opened.at(-1)!;
  /** Answers each request of a kind that waits. */
  const answer = async (cmd: string, data?: unknown) => {
    await settled();
    await up().reply(up().take(cmd), data);
  };
  return { client, opened: service.opened, up, answer };
}

export function fakeDevices() {
  const heard: { sound(samples: Float32Array): void; lost(): void }[] = [];
  const done: string[] = [];
  const played: number[] = [];
  let sounding: number | undefined;
  const microphone: Microphone = async (_device, on) => {
    heard.push(on);
    return { bands: () => [], close: () => void done.push('microphone') };
  };
  const speaker: Speaker = async () => ({
    play: (samples) => {
      played.push(samples.length);
      sounding = 1;
    },
    endsAt: () => 99,
    soundingSince: () => sounding,
    bands: () => [],
    hush: () => (sounding = undefined),
    duck: () => {},
    close: () => void done.push('speaker'),
  });
  return { microphone, speaker, done, played, hear: (length = 1600, level = 0) => heard.at(-1)!.sound(new Float32Array(length).fill(level)), silence: () => (sounding = undefined) };
}
