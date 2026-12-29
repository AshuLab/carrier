import { attachedAt, messageWith, splitMessage } from '../../../../src/client/message/attachments.ts';
import { joined, quoted, unquoted } from '../../../../src/client/message/composing.ts';
import { draftReference, referenceOf } from '../message/drafts.ts';
import type { Box } from './box-state.ts';

const SAVE_WAIT_MS = 500;

/** The copy of what is not sent that the host keeps, for any client to go on with. */
export function boxDraft({ host, conversation, sessionId, state, set }: Box) {
  let hydrated = false;
  let saved = 'null';
  let timer: ReturnType<typeof setTimeout> | undefined;
  /** The message on its way that the host was not asked to take yet: it wakes the agent first. */
  let waking: string | undefined;

  /** The messages that wait go with the text: a page that closes loses none. */
  const unsent = () => {
    const { text, quote, queued, files: attached, references } = state();
    const all = [waking, queued, messageWith(quoted(quote, text), attached)].filter((message) => message !== undefined && message !== '') as string[];
    const { text: words, files: ready } = splitMessage(all.length === 0 ? '' : all.reduce(joined));
    const sizes = new Map(attached.map(({ copy, size }) => [copy?.id, size]));
    const kept = ready.flatMap(({ name, copy }) => (copy === undefined ? [] : [{ id: copy.id, name, path: copy.path, size: sizes.get(copy.id) ?? 0 }]));
    return words.trim() === '' && kept.length === 0 ? null : { text: words, files: kept, references: references.map(draftReference) };
  };
  const save = async () => {
    clearTimeout(timer);
    const draft = unsent();
    const now = JSON.stringify(draft);
    if (hydrated === false || now === saved) return;
    const before = saved;
    saved = now;
    try {
      await host.ask('setDraft', { sessionId, draft: draft && { ...draft, updatedAt: Date.now() } });
    } catch (error) {
      if (saved === now) saved = before;
      throw error;
    }
  };
  const saveSoon = () => {
    clearTimeout(timer);
    timer = setTimeout(() => void (state().sending === undefined && save().catch(() => {})), SAVE_WAIT_MS); // the text is still here, and the next change saves it again
  };

  return {
    /** Keeps it now, whatever is on its way: the page goes. */
    save,
    saveSoon,
    isSaved: () => JSON.stringify(unsent()) === saved,
    /** Fills the box with what the host keeps, once, if nothing is written yet. */
    hydrate: () => {
      const { session } = conversation.state();
      if (hydrated || session === undefined) return;
      hydrated = true;
      const { draft } = session;
      if (!draft || state().text.trim() !== '' || state().files.length > 0) return saveSoon();
      const attached = (draft.files ?? []).map(({ id, name, size, path }) => attachedAt(id, name, path, size));
      set({ ...unquoted(draft.text), files: attached, references: (draft.references ?? []).flatMap(referenceOf) });
      saved = JSON.stringify(unsent());
    },
    setWaking: (message: string | undefined) => void (waking = message),
    /** The host drops the draft with the message it takes. */
    taken: () => void (saved = 'null'),
    forget: () => clearTimeout(timer),
  };
}
