import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { preferencesStore } from '../client/preferences/preferences.ts';
import { callSettings, settingsFile } from './settings.ts';

let folder: string;
beforeEach(() => void (folder = mkdtempSync(join(tmpdir(), 'carrier-call-settings-'))));
afterEach(() => rmSync(folder, { recursive: true, force: true }));

const agent = (name: string, harness = 'claude') => ({ name, harness, found: true });
const voice = (id: string) => ({ id, name: id.toUpperCase(), female: true, trait: 'gentle' });
const models = (state: string) => [
  { id: 'ear', name: 'Ear', does: 'hears', inCalls: true, languages: ['es', 'en'], state: { is: 'ready' } },
  { id: 'mouth', name: 'Mouth', does: 'speaks', languages: ['es', 'en', 'fr'], voices: [voice('ana'), voice('leo')], state: { is: state } },
];

function settings(state = 'ready') {
  const sounds = new Set<(sound: string, rate: number) => void>();
  const spoken: unknown[] = [];
  const parts = {
    host: {
      connection: { ask: async (_: string, { agent }: { agent: string }) => ({ options: [{ id: 'model', values: [{ id: `${agent}-fast`, label: 'Fast' }] }] }) },
      catalog: { state: () => ({ offers: { agents: [agent('work'), agent('home'), agent('agy', 'agy'), agent('opencode', 'opencode')] } }) },
    },
    audio: {
      refresh: async () => models(state),
      hold: () => () => {},
      utterance: (on: (sound: string, rate: number) => void) => (sounds.add(on), { name: '1', close: () => sounds.delete(on) }),
      ask: async (_: string, asked: unknown) => {
        spoken.push(asked);
        for (const one of sounds) for (const bytes of [[1, 2], [3, 4]]) one(Buffer.from(bytes).toString('base64'), 24_000);
      },
    },
    preferences: preferencesStore(settingsFile(join(folder, 'call', 'settings.json'))),
  };
  return { ...callSettings(parts as unknown as Parameters<typeof callSettings>[0]), spoken };
}

test('with nothing chosen, says what a call takes and what there is', async () => {
  expect(await settings().read('es-AR')).toEqual({
    agents: ['work', 'home'], agent: 'work', models: [{ id: 'work-fast', label: 'Fast' }], model: '',
    languages: ['es', 'en'], language: '', spoken: 'es', voices: [voice('ana'), voice('leo')], voice: 'ana', canSample: true, messageBox: false,
  });
});

test('what is chosen is kept on the host, and another agent puts the model back', async () => {
  await settings().change({ locale: 'es', model: 'work-fast', voice: 'leo', language: 'en', messageBox: true });
  expect(await settings().read('es')).toMatchObject({ agent: 'work', model: 'work-fast', voice: 'leo', language: 'en', spoken: 'en', messageBox: true });
  await settings().change({ locale: 'es', agent: 'home' });
  expect(await settings().read('es')).toMatchObject({ agent: 'home', model: '', voice: 'leo' });
});

test('a sample is one sound, in the language of the calls, and downloads nothing', async () => {
  const { sample, spoken } = settings();
  expect(await sample({ locale: 'es', voice: 'leo' })).toEqual({ sound: Buffer.from([1, 2, 3, 4]).toString('base64'), rate: 24_000 });
  expect(spoken).toMatchObject([{ model: 'mouth', voice: 'leo', language: 'es' }]);
  await expect(settings('absent').sample({ locale: 'es', voice: 'leo' })).rejects.toMatchObject({ code: 'audio.notDownloaded' });
  await expect(sample({ locale: 'es', voice: 'nobody' })).rejects.toMatchObject({ code: 'audio.unknownVoice' });
});
