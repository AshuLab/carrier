import type { AskMachine } from '../../connection/machine.ts';
import { resource } from '../base/resource.ts';
import { store } from '../../../../src/client/base/store.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { sendRecording } from './recording.ts';
import { dictationSession, type DictationField, type Dictated, type Listen } from './session.ts';
import type { Range } from './tentative-text.ts';

/** What the person dictates with. Each dictation takes the model that is chosen when it starts. */
export type Recognizer = {
  listen: Listen;
  /** No model is downloaded; false while that is not known. */
  noModel: () => boolean;
  subscribe: (listener: () => void) => () => void;
  /** Keeps its model ready from now on, when the person wants that. */
  start: () => void;
};

/** Where the text of a dictation in no box went; the last three are why it was only copied. */
export type Delivered = 'pasted' | 'copied' | 'noField' | 'noPermission' | 'secureField';

/** The owner of a dictation that is in no box: its text goes where the cursor is, or is copied. */
export const ANYWHERE = 'anywhere';
const DAY_MS = 86_400_000;
/** After the page is drawn. */
const SWEEP_MS = 10_000;

/** Dictation in the message boxes, with its cleanup and what is kept of it. There is none without a recognizer. */
type Parts = { ask: AskMachine; preferences: PreferencesStore; recognizer?: Recognizer; /** Puts a text where the cursor is, in any app. */ deliver?: (text: string) => Promise<Delivered> };

export function dictation({ ask, preferences, recognizer, deliver }: Parts) {
  const anywhere = store<{ text: string; tentative?: Range; /** `going` until it is known. */ delivered?: Delivered | 'going' }>({ text: '' });
  const kept = resource((read) => (read(), () => {}), () => ask('dictations', {}));
  const chosen = () => {
    const { 'dictation.cleanup.enabled': on, 'dictation.cleanup.server': server, 'dictation.cleanup.model': model, 'dictation.cleanup.prompt': prompt } = preferences.state();
    return on && server && model ? { server, model, prompt } : undefined;
  };
  let cleaner: string | undefined;
  const keep = async ({ owner, started, ending, sound = [], ...rest }: Dictated) => {
    if (owner === ANYWHERE && ending === 'stopped' && rest.text !== '' && deliver) {
      anywhere.set({ delivered: 'going' });
      const text = rest.cleaned ?? rest.text;
      anywhere.set({ text, tentative: undefined, delivered: await deliver(text).catch(() => 'copied' as const) });
    }
    if (rest.model === '') return; // nothing heard it
    const keepText = preferences.state()['dictation.history.keepText'];
    const outcome = ending === 'stopped' ? 'pasted' : ending;
    const { dictationId } = await ask('recordDictation', { keep: keepText, dictation: { ...rest, started: started.toISOString(), outcome, ...(rest.cleaned !== undefined && { cleanupModel: cleaner }) } });
    if (dictationId !== undefined) await sendRecording(ask, dictationId, sound).catch(() => {}); // its text is kept
    await kept.refresh();
  };
  const session = recognizer && dictationSession({ listen: recognizer.listen, onEnd: (dictated) => void keep(dictated).catch(() => {}) }); // the text is in the box, which is what counts
  const changed = async (act: Promise<unknown>) => {
    await act;
    await kept.refresh();
  };
  const start = (field: DictationField) => {
    const cleanup = chosen();
    cleaner = cleanup?.model;
    const { 'dictation.history.keepText': keepText, 'dictation.history.keepAudio': keepAudio } = preferences.state();
    session?.start({ field, keepsSound: keepText && keepAudio, ...(cleanup && { clean: async (text: string) => (await ask('cleanUp', { ...cleanup, text })).text }) });
  };
  /** Deletes the recordings older than the person wants. */
  const sweep = async () => {
    const days = preferences.state()['dictation.history.deleteAudioAfter'];
    if (days > 0) await changed(ask('deleteDictationAudio', { days }));
  };
  return {
    session,
    /** What is dictated in no box. */
    anywhere: { state: anywhere.state, subscribe: anywhere.subscribe },
    start: () => {
      const run = () => void sweep().catch(() => {}); // the next one does it
      let was = preferences.state()['dictation.history.deleteAudioAfter'];
      preferences.subscribe(() => {
        const now = preferences.state()['dictation.history.deleteAudioAfter'];
        if (now !== was) run();
        was = now;
      });
      setTimeout(run, SWEEP_MS);
      setInterval(run, DAY_MS);
    },
    deleteAllAudio: () => changed(ask('deleteDictationAudio', {})),
    /** Why the box has no microphone; undefined when it has. */
    missing: (): 'off' | 'noRecognizer' | 'noModel' | undefined =>
      preferences.state()['dictation.enabled'] === false ? 'off' : recognizer === undefined ? 'noRecognizer' : recognizer.noModel() ? 'noModel' : undefined,
    subscribeMissing: (listener: () => void) => recognizer?.subscribe(listener) ?? (() => {}),
    dictate: start,
    stopAnywhere: () => session?.stop(ANYWHERE),
    /** Begins to dictate in no box, or ends the one that does: what the keys of any app and the menu do. */
    toggleAnywhere: () => {
      const { status, owner } = session?.state() ?? {};
      if (status !== 'idle' && owner === ANYWHERE) return session!.stop(ANYWHERE);
      anywhere.set({ text: '', tentative: undefined, delivered: undefined });
      const { state, set } = anywhere;
      start({ owner: ANYWHERE, text: () => state().text, caret: () => state().text.length, put: (text, _caret, tentative) => set({ text, tentative }) });
    },
    /** What was dictated and its counters, read when it starts and after each change. */
    kept,
    remove: (dictationId: string) => changed(ask('deleteDictation', { dictationId })),
    resetStatistics: () => changed(ask('resetDictationStatistics', {})),
    /** The models of the server that is chosen, or why there are none. */
    cleanupModels: async () => {
      const server = preferences.state()['dictation.cleanup.server'];
      return server === undefined ? [] : (await ask('cleanupModels', { server })).models;
    },
    /** A model belongs to its server, so another server has none chosen. */
    chooseServer: (server: 'lmStudio' | 'ollama') => {
      preferences.set('dictation.cleanup.server', server);
      preferences.set('dictation.cleanup.model', undefined);
    },
    /** What the prompt makes of a text, to try it. */
    tryCleanup: async (text: string) => {
      const cleanup = chosen();
      return cleanup && (await ask('cleanUp', { ...cleanup, text })).text;
    },
  };
}
export type Dictation = ReturnType<typeof dictation>;
