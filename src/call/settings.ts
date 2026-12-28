import { readFileSync } from 'node:fs';
import { createScopedLogger } from '@ashulab/universal-logger';
import { Refused } from '../../web/src/connection/service.ts';
import type { AudioClient } from '../../web/src/core/audio/client.ts';
import { callEar, callVoiceModel } from '../../web/src/core/audio/models.ts';
import { callLanguage, callLanguages, callPhrases } from '../../web/src/core/call/language.ts';
import { callAgents, type CallHost } from '../../web/src/core/call/operator.ts';
import type { Memory, PreferencesStore } from '../../web/src/core/preferences/preferences.ts';
import { writePrivate } from '../config/private-file.ts';
import type { CallRequest, CallSample, CallSettings } from './requests.ts';

const log = createScopedLogger('call');

/** The preferences of the calls of phones, in a file of this host: every phone that calls it has the same ones. */
export const settingsFile = (path: string): Memory => ({
  getItem: () => {
    try {
      return readFileSync(path, 'utf8');
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code !== 'ENOENT') log.warn('the settings of calls could not be read', error);
      return null;
    }
  },
  setItem: (_key, text) => writePrivate(path, text),
});

type Asked<Cmd extends CallRequest['cmd']> = Omit<Extract<CallRequest, { cmd: Cmd }>, 'id' | 'cmd'>;
type Parts = { host: Pick<CallHost, 'connection' | 'catalog'>; audio: Pick<AudioClient, 'ask' | 'hold' | 'refresh' | 'utterance'>; preferences: PreferencesStore };

/** What the Calls page of the web page chooses, for a phone to choose. */
export function callSettings({ host, audio, preferences }: Parts) {
  /** The language of a call and the model that speaks it. */
  const speaking = async (locale: string) => {
    const all = await audio.refresh();
    const chosen = preferences.state();
    const spoken = callLanguage(chosen['call.language'], locale);
    return { all, spoken, model: callVoiceModel(all, chosen['call.voiceModel'], spoken) };
  };
  const modelsOf = async (agent: string): Promise<CallSettings['models']> => {
    try {
      const { options } = await host.connection.ask('agentOptions', { agent });
      return options.find(({ id }) => id === 'model')?.values.map(({ id, label }) => ({ id, label })) ?? [];
    } catch (error) {
      log.warn('the models of an agent could not be read', error); // the rest can still be chosen
      return [];
    }
  };

  const read = async (locale: string): Promise<CallSettings> => {
    const chosen = preferences.state();
    const agents = callAgents(host.catalog.state()).map(({ name }) => name);
    const agent = agents.find((name) => name === chosen['call.provider']) ?? agents[0];
    const [{ all, spoken, model }, models] = await Promise.all([speaking(locale), agent === undefined ? [] : modelsOf(agent)]);
    const voices = model?.voices ?? [];
    return {
      agents,
      agent,
      models,
      model: models.some(({ id }) => id === chosen['call.model']) ? chosen['call.model'] : '',
      languages: callLanguages.filter((language) => callEar(all, chosen['call.listeningModel'], language) && callVoiceModel(all, chosen['call.voiceModel'], language)),
      language: chosen['call.language'],
      spoken,
      voices,
      voice: (voices.find(({ id }) => id === chosen['call.voice']) ?? voices[0])?.id,
      canSample: model?.state.is === 'ready',
      messageBox: chosen['call.messageBox'],
    };
  };

  return {
    read,
    change: async ({ locale, agent, model, language, voice, messageBox }: Asked<'change'>) => {
      if (agent !== undefined) {
        preferences.set('call.provider', agent);
        preferences.set('call.model', undefined); // a model is of its agent
      }
      if (model !== undefined) preferences.set('call.model', model);
      if (language !== undefined) preferences.set('call.language', language);
      if (voice !== undefined) preferences.set('call.voice', voice);
      if (messageBox !== undefined) preferences.set('call.messageBox', messageBox);
      return read(locale);
    },
    sample: async ({ locale, voice: wanted }: Asked<'sample'>): Promise<CallSample> => {
      const release = audio.hold();
      const pieces: Buffer[] = [];
      let rate = 0;
      const utterance = audio.utterance((sound, at) => {
        pieces.push(Buffer.from(sound, 'base64'));
        rate = at;
      });
      try {
        const { spoken, model } = await speaking(locale);
        const voice = model?.voices.find(({ id }) => id === wanted);
        if (model === undefined || voice === undefined) throw new Refused(`there is no voice named ${wanted}`, 'audio.unknownVoice', { model: model?.name ?? '', voice: wanted });
        // hearing a voice never starts a download nobody asked for
        if (model.state.is !== 'ready') throw new Refused(`${model.name} is not downloaded`, 'audio.notDownloaded', { model: model.name });
        await audio.ask('speak', { utterance: utterance.name, model: model.id, voice: voice.id, language: spoken, text: callPhrases[spoken].sample(voice.name) });
        return { sound: Buffer.concat(pieces).toString('base64'), rate };
      } finally {
        utterance.close();
        release();
      }
    },
  };
}
