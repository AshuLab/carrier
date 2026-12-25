import type { AskMachine } from '../../connection/machine.ts';
import { resource } from '../base/resource.ts';
import type { PreferencesStore } from '../preferences/preferences.ts';
import { dictationSession, type DictationField, type Dictated, type Listen } from './session.ts';

/** What the person dictates with: the speech model they chose and what listens with it. */
export type Recognizer = { model: string; listen: Listen };

/** Dictation in the message boxes, with its cleanup and what is kept of it. There is none without a recognizer. */
export function dictation({ ask, preferences, recognizer }: { ask: AskMachine; preferences: PreferencesStore; recognizer?: Recognizer }) {
  const kept = resource((read) => (read(), () => {}), () => ask('dictations', {}));
  const chosen = () => {
    const { 'dictation.cleanup.enabled': on, 'dictation.cleanup.server': server, 'dictation.cleanup.model': model, 'dictation.cleanup.prompt': prompt } = preferences.state();
    return on && server && model ? { server, model, prompt } : undefined;
  };
  let cleaner: string | undefined;
  const keep = async ({ started, ending, ...rest }: Dictated) => {
    const keepText = preferences.state()['dictation.history.keepText'];
    const outcome = ending === 'stopped' ? 'pasted' : ending;
    await ask('recordDictation', { keep: keepText, dictation: { ...rest, started: started.toISOString(), model: recognizer!.model, outcome, ...(rest.cleaned !== undefined && { cleanupModel: cleaner }) } });
    await kept.refresh();
  };
  const session = recognizer && dictationSession({ listen: recognizer.listen, onEnd: (dictated) => void keep(dictated).catch(() => {}) }); // the text is in the box, which is what counts
  const changed = async (act: Promise<unknown>) => {
    await act;
    await kept.refresh();
  };
  return {
    session,
    /** Why the box has no microphone; undefined when it has. */
    missing: (): 'off' | 'noRecognizer' | undefined => (preferences.state()['dictation.enabled'] === false ? 'off' : session === undefined ? 'noRecognizer' : undefined),
    start: (field: DictationField) => {
      const cleanup = chosen();
      cleaner = cleanup?.model;
      session?.start({ field, ...(cleanup && { clean: async (text: string) => (await ask('cleanUp', { ...cleanup, text })).text }) });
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
