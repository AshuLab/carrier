import { createScopedLogger } from '@ashulab/universal-logger';
import type { Clock } from '../orchestration/clock.ts';
import type { DetectorFrom, Engine } from './engines/engine.ts';
import { call } from './hearing/call.ts';
import { dictation } from './hearing/dictation.ts';
import type { Hearing } from './hearing/hearing.ts';
import { loadedModels } from './loaded.ts';
import type { HearingModel, Model, SpeakingModel } from './models/model.ts';
import type { ModelStore } from './models/store.ts';
import { decodeSound } from './pcm.ts';
import { AudioRefused } from './refused.ts';
import type { AudioNotice, AudioReplies, Heard } from './replies.ts';
import type { AudioRequest } from './requests.ts';
import { utter } from './speaking/utterance.ts';

const log = createScopedLogger('audio');

type Request<Cmd> = Extract<AudioRequest, { cmd: Cmd }>;
/** `over`: it ended by itself, so what the client still sends for it is let be. */
type Stream = { hearing: Hearing; release: () => void; over: boolean; finishing: boolean };

export type AudioServiceDeps = { store: ModelStore; engines: Record<string, Engine>; detectorFrom: DetectorFrom; clock: Clock };

/** What answers the requests of the audio core; `connect` once for each client. `stop` is the server's. */
export function audioService({ store, engines, detectorFrom, clock }: AudioServiceDeps) {
  const clients = new Set<(notice: AudioNotice) => void>();
  const tellModels = () => {
    if (clients.size === 0) return;
    const models = store.list();
    clients.forEach((send) => send({ event: 'models', models }));
  };
  const loaded = loadedModels({ store, engines, clock, changed: tellModels });
  const unsubscribe = store.subscribe(tellModels);

  function modelThat<Does extends Model['does']>(id: string, does: Does) {
    const model = store.find(id);
    if (model.does !== does) throw new AudioRefused('audio.wrongModel', `${model.name} does not do that`, { model: model.name });
    return model as Extract<Model, { does: Does }>;
  }

  function connect(send: (notice: AudioNotice) => void) {
    clients.add(send);
    const streams = new Map<string, Stream>();
    const utterances = new Map<string, AbortController>();
    /** What this client prepared: a model of each kind. */
    const kept = new Map<Model['does'], () => void>();

    const streamOf = (name: string) => {
      const stream = streams.get(name);
      if (stream === undefined) throw new AudioRefused('audio.unknownStream', 'It is no longer listening');
      return stream;
    };

    const drop = (name: string, stream: Stream) => {
      stream.hearing.leave();
      stream.release();
      if (streams.get(name) === stream) streams.delete(name);
    };

    const listen = async ({ stream: name, model: id, language, how }: Request<'listen'>) => {
      if (streams.get(name)?.over === false) throw new AudioRefused('audio.streamTaken', 'That name is already in use');
      const model: HearingModel = modelThat(id, 'hears');
      if (how === 'call' && model.inCalls === false) throw new AudioRefused('audio.wrongModel', `${model.name} does not do that`, { model: model.name });
      const detector = how === 'call' ? detectorFrom(store.detector()) : undefined;
      const use = loaded.ear(id);
      const tell = (heard: Heard) => {
        send({ event: 'heard', stream: name, heard });
        if (heard.is !== 'ended' && heard.is !== 'failed') return;
        stream.over = true;
        use.release();
        if (stream.finishing && streams.get(name) === stream) streams.delete(name);
      };
      const hearing = detector === undefined ? dictation({ ear: use.ready, language, partial: model.partial, tell }) : call({ ear: use.ready, detector, language, tell });
      const stream: Stream = { hearing, release: use.release, over: false, finishing: false };
      streams.set(name, stream);
      try {
        await use.ready;
      } catch (error) {
        drop(name, stream);
        throw error;
      }
    };

    const speak = async ({ utterance: name, model: id, voice, language, text }: Request<'speak'>): Promise<AudioReplies['speak']> => {
      if (utterances.has(name)) throw new AudioRefused('audio.streamTaken', 'That name is already in use');
      const model: SpeakingModel = modelThat(id, 'speaks');
      if (model.voices.every((known) => known.id !== voice)) throw new AudioRefused('audio.unknownVoice', `${model.name} has no voice named ${voice}`, { model: model.name, voice });
      const hush = new AbortController();
      utterances.set(name, hush);
      const use = loaded.mouth(id);
      try {
        const made = await utter(use.ready, { text, voice, language }, hush.signal, (sound, rate) => send({ event: 'sound', utterance: name, sound, rate }));
        return { made };
      } catch (error) {
        if (error instanceof AudioRefused) throw error;
        // the engine's words may hold the text, so neither the log nor the reply carries them
        log.error(`${id} failed while speaking`, { kind: (error as Error).name });
        throw new AudioRefused('audio.stopped', 'The speech model stopped: it failed while speaking', { detail: 'it failed while speaking' });
      } finally {
        utterances.delete(name);
        use.release();
      }
    };

    return {
      /** What it does before its first `await` happens in the order the requests arrive, so nobody has to wait for a reply to send the next. */
      async handle(request: Exclude<AudioRequest, { cmd: 'stop' }>): Promise<unknown> {
        switch (request.cmd) {
          case 'models':
            return { models: store.list() } satisfies AudioReplies['models'];
          case 'download':
            return store.download(request.model);
          case 'cancelDownload':
            return store.cancel(request.model);
          case 'deleteModel':
            store.remove(request.model);
            return loaded.drop(request.model);
          case 'prepare': {
            const { does } = store.find(request.model);
            const use = does === 'hears' ? loaded.ear(request.model) : loaded.mouth(request.model);
            const before = kept.get(does);
            kept.set(does, loaded.keep(request.model));
            before?.();
            try {
              await use.ready;
            } finally {
              use.release();
            }
            return;
          }
          case 'listen':
            return listen(request);
          case 'hear': {
            const stream = streamOf(request.stream);
            if (stream.over === false) stream.hearing.hear(decodeSound(request.sound));
            return;
          }
          case 'follow':
            return streamOf(request.stream).hearing.follow(request.on);
          case 'forget':
            return streamOf(request.stream).hearing.forget();
          case 'finish': {
            const stream = streamOf(request.stream);
            if (stream.over) return void streams.delete(request.stream);
            stream.finishing = true;
            return stream.hearing.finish();
          }
          case 'leave':
            return drop(request.stream, streamOf(request.stream));
          case 'speak':
            return speak(request);
          case 'hush':
            return utterances.get(request.utterance)?.abort();
        }
      },
      close() {
        clients.delete(send);
        for (const [name, stream] of streams) drop(name, stream);
        for (const hush of utterances.values()) hush.abort();
        for (const letGo of kept.values()) letGo();
      },
    };
  }

  return {
    connect,
    inUse: loaded.inUse,
    close() {
      unsubscribe();
      loaded.close();
    },
  };
}
