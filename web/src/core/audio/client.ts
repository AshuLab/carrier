import type { AudioNotice, Heard, ModelStatus } from '../../connection/protocol.ts';
import { connectService, Disconnected, type AskOf, type Service } from '../../connection/service.ts';
import type { OpenTransport } from '../../connection/transport.ts';
import { store } from '../base/store.ts';

type Stream = { heard(heard: Heard): void; lost(cause: Error): void };
type Sound = (sound: string, rate: number) => void;
/** `models` is what was last told of them, undefined while nobody asked; `lost` says the connection dropped since. */
export type AudioState = { models?: ModelStatus[]; lost?: Error };

/** The connection to the audio core. It is there only while something holds it: the core ends, and frees its models, when its last client leaves. */
export function audioClient(open: OpenTransport) {
  const { state, set, subscribe } = store<AudioState>({});
  const streams = new Map<string, Stream>();
  const utterances = new Map<string, Sound>();
  let service: Service<'audio'> | undefined;
  let holds = 0;
  let downloading: (() => void) | undefined;
  let names = 0;

  const hold = () => {
    let isHeld = true;
    holds++;
    return () => {
      if (isHeld === false) return;
      isHeld = false;
      if (--holds > 0) return;
      service?.close();
      service = undefined;
    };
  };
  const tell = (models: ModelStatus[]) => {
    const busy = models.some((model) => model.state.is === 'downloading');
    if (busy) downloading ??= hold(); // its progress is followed also with its screen left
    set({ models, lost: undefined });
    if (busy) return;
    downloading?.();
    downloading = undefined;
  };
  const notice = (told: AudioNotice) => {
    if (told.event === 'models') tell(told.models);
    else if (told.event === 'heard') streams.get(told.stream)?.heard(told.heard);
    else utterances.get(told.utterance)?.(told.sound, told.rate);
  };
  const lost = () => {
    service = undefined;
    const cause = new Disconnected('the audio core is gone');
    const gone = [...streams.values()];
    streams.clear();
    utterances.clear();
    downloading?.();
    downloading = undefined;
    set({ lost: cause });
    for (const stream of gone) stream.lost(cause);
  };

  /** Connects when there is no connection; the connection lasts at least as long as the answer. */
  const ask: AskOf<'audio'> = async (cmd, fields) => {
    const release = hold();
    try {
      service ??= connectService('audio', open, { ready: () => {}, notice, ended: lost });
      return await service.ask(cmd, fields);
    } finally {
      release();
    }
  };
  const refresh = async () => {
    const release = hold();
    try {
      const { models } = await ask('models', {});
      tell(models);
      return models;
    } finally {
      release();
    }
  };
  /** Registers who is told of one stream or utterance, under a name of its own. */
  const routed = <Told>(all: Map<string, Told>, told: Told) => {
    const name = String(++names);
    all.set(name, told);
    return { name, close: () => void all.delete(name) };
  };

  return {
    state,
    subscribe,
    hold,
    ask,
    refresh,
    /** The list read after the request, so that what was told before its answer is not missed. */
    change: async (cmd: 'download' | 'cancelDownload' | 'deleteModel', model: string) => {
      const release = hold();
      try {
        await ask(cmd, { model });
        return await refresh();
      } finally {
        release();
      }
    },
    stream: (on: Stream) => routed(streams, on),
    utterance: (on: Sound) => routed(utterances, on),
  };
}
export type AudioClient = ReturnType<typeof audioClient>;
