import type { AskMachine } from '../../connection/machine.ts';
import { resource } from '../base/resource.ts';
import type { PreferencesStore } from '../preferences/preferences.ts';
import { dictationSession, type DictationField, type Dictated, type Listen } from './session.ts';

/** What the person dictates with. Each dictation takes the model that is chosen when it starts. */
export type Recognizer = {
  listen: Listen;
  /** No model is downloaded; false while that is not known. */
  noModel: () => boolean;
  subscribe: (listener: () => void) => () => void;
  /** Keeps its model ready from now on, when the person wants that. */
  start: () => void;
};

/** The owner of a dictation that is in no box: its text is copied. */
export const ANYWHERE = 'anywhere';

/** Dictation in the message boxes, with its cleanup and what is kept of it. There is none without a recognizer. */
type Parts = { ask: AskMachine; preferences: PreferencesStore; recognizer?: Recognizer; /** Puts a text in the clipboard. */ copy?: (text: string) => void };

export function dictation({ ask, preferences, recognizer, copy }: Parts) {
  const kept = resource((read) => (read(), () => {}), () => ask('dictations', {}));
  const chosen = () => {
    const { 'dictation.cleanup.enabled': on, 'dictation.cleanup.server': server, 'dictation.cleanup.model': model, 'dictation.cleanup.prompt': prompt } = preferences.state();
    return on && server && model ? { server, model, prompt } : undefined;
  };
  let cleaner: string | undefined;
  const keep = async ({ owner, started, ending, ...rest }: Dictated) => {
    if (owner === ANYWHERE && ending === 'stopped' && rest.text !== '') copy?.(rest.cleaned ?? rest.text);
    if (rest.model === '') return; // nothing heard it
    const keepText = preferences.state()['dictation.history.keepText'];
    const outcome = ending === 'stopped' ? 'pasted' : ending;
    await ask('recordDictation', { keep: keepText, dictation: { ...rest, started: started.toISOString(), outcome, ...(rest.cleaned !== undefined && { cleanupModel: cleaner }) } });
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
    session?.start({ field, ...(cleanup && { clean: async (text: string) => (await ask('cleanUp', { ...cleanup, text })).text }) });
  };
  return {
    session,
    /** Why the box has no microphone; undefined when it has. */
    missing: (): 'off' | 'noRecognizer' | 'noModel' | undefined =>
      preferences.state()['dictation.enabled'] === false ? 'off' : recognizer === undefined ? 'noRecognizer' : recognizer.noModel() ? 'noModel' : undefined,
    subscribeMissing: (listener: () => void) => recognizer?.subscribe(listener) ?? (() => {}),
    start,
    /** Begins to dictate in no box, or ends the one that does: what the keys of any app and the menu do. */
    toggleAnywhere: () => {
      const { status, owner } = session?.state() ?? {};
      if (status !== 'idle' && owner === ANYWHERE) return session!.stop(ANYWHERE);
      let text = '';
      start({ owner: ANYWHERE, text: () => text, caret: () => text.length, put: (next) => void (text = next) });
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
