import type { ModelStatus } from '../../connection/protocol.ts';
import { Refused } from '../../connection/service.ts';
import { saver } from '../base/saver.ts';
import * as copy from '../copy/copy.generated.ts';
import type { PreferencesStore } from '../preferences/preferences.ts';
import type { AudioClient } from './client.ts';

export type HearingModel = Extract<ModelStatus, { does: 'hears' }>;
export type SpeakingModel = Extract<ModelStatus, { does: 'speaks' }>;

const hearing = (models: ModelStatus[]) => models.filter((model): model is HearingModel => model.does === 'hears');
const savedOrFirst = <Model extends ModelStatus>(models: Model[], saved: string | undefined) => models.find(({ id }) => id === saved) ?? models[0];

/** The one a dictation uses: the chosen one when it is downloaded, else the first that is. Undefined when none is. */
export const dictationModel = (models: ModelStatus[], saved: string | undefined) => savedOrFirst(hearing(models).filter(({ state }) => state.is === 'ready'), saved);
/** The one that hears a call, downloaded or not: a call downloads what it lacks. */
export const callEar = (models: ModelStatus[], saved: string, language: string) =>
  savedOrFirst(hearing(models).filter(({ inCalls, languages }) => inCalls && languages.includes(language)), saved);
export const callVoiceModel = (models: ModelStatus[], saved: string, language: string) =>
  savedOrFirst(models.filter((model): model is SpeakingModel => model.does === 'speaks' && model.languages.includes(language)), saved);

export type CallNeeds = { is: 'downloading'; part: number } | { is: 'failed'; error: string; ids: string[] } | { is: 'absent'; bytes: number; ids: string[] };
/** What the two models of a call lack to be on the disk; undefined when nothing. */
export function callNeeds(models: ModelStatus[], saved: { ear: string; voice: string }, language: string): CallNeeds | undefined {
  const both = [callEar(models, saved.ear, language), callVoiceModel(models, saved.voice, language)].filter((model) => model !== undefined);
  const lacking = both.filter(({ state }) => state.is !== 'ready');
  const ids = lacking.map(({ id }) => id);
  const bytesOf = (some: ModelStatus[]) => some.reduce((bytes, model) => bytes + model.bytes, 0);
  if (lacking.some(({ state }) => state.is === 'downloading')) return { is: 'downloading', part: both.reduce((done, { state, bytes }) => done + bytes * (state.is === 'ready' ? 1 : state.is === 'downloading' ? state.part : 0), 0) / bytesOf(both) };
  for (const { state } of lacking) if (state.is === 'failed') return { is: 'failed', error: state.error, ids };
  return lacking.length === 0 ? undefined : { is: 'absent', bytes: bytesOf(lacking), ids };
}

/** Resolves once a model is on the disk, downloading it if nobody is. */
export async function downloaded(client: AudioClient, modelId: string, locale: string): Promise<void> {
  const release = client.hold();
  let leave = () => {};
  try {
    await new Promise<void>((resolve, reject) => {
      let isStarted = false;
      const look = () => {
        const { models, lost } = client.state();
        if (lost) return reject(lost);
        const state = models?.find(({ id }) => id === modelId)?.state;
        if (state?.is === 'ready') resolve();
        else if (isStarted && state?.is === 'failed') reject(new Refused(state.error, state.code, state.params));
        else if (isStarted && state?.is === 'absent') reject(new Error(copy.callsDownloadCancelled(locale)));
      };
      client
        .refresh()
        .then(async (models) => {
          const is = models.find(({ id }) => id === modelId)?.state.is;
          if (is === 'absent' || is === 'failed') await client.change('download', modelId);
          isStarted = true;
          leave = client.subscribe(look);
          look();
        })
        .catch(reject);
    });
  } finally {
    leave();
    release();
  }
}

export type ModelUse = 'dictation' | 'callEar' | 'callVoice';
const preferenceOf = { dictation: 'dictation.model', callEar: 'call.listeningModel', callVoice: 'call.voiceModel' } as const;

/** The models of this machine for Settings: the list, what is done to them and which is used for what. */
export function audioModels(client: AudioClient, preferences: PreferencesStore) {
  /** By the model's id, and `models` for the list. */
  const changes = saver();
  let release: (() => void) | undefined;
  const change = (cmd: Parameters<AudioClient['change']>[0]) => (modelId: string) => changes.save(modelId, () => client.change(cmd, modelId));
  const refresh = () => changes.save('models', client.refresh);
  return {
    state: client.state,
    subscribe: client.subscribe,
    changes,
    start: () => {
      release ??= client.hold();
      void refresh();
    },
    stop: () => {
      release?.();
      release = undefined;
    },
    refresh,
    download: change('download'),
    cancel: change('cancelDownload'),
    remove: change('deleteModel'),
    /** Which model each use takes now. */
    chosen: (language: string): Record<ModelUse, string | undefined> => {
      const models = client.state().models ?? [];
      const saved = preferences.state();
      return {
        dictation: dictationModel(models, saved['dictation.model'])?.id,
        callEar: callEar(models, saved['call.listeningModel'], language)?.id,
        callVoice: callVoiceModel(models, saved['call.voiceModel'], language)?.id,
      };
    },
    choose: (use: ModelUse, modelId: string) => preferences.set(preferenceOf[use], modelId),
  };
}
export type AudioModels = ReturnType<typeof audioModels>;
