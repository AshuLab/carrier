import type { NewSessionDraftPlan, PlanRequest } from '../../../../src/client/connection/protocol.ts';
import { attachedAt, splitMessage } from '../../../../src/client/message/attachments.ts';
import { quoted, unquoted } from '../../../../src/client/message/composing.ts';
import { draftOf, draftReference, referenceOf } from '../message/drafts.ts';
import type { NewSessionDraft } from '../../../../src/client/sessions/sessions.ts';
import type { AgentChoice } from './agent.ts';
import type { PlaceChoice } from './place.ts';
import { found, unwritten, written, type Draft } from './state.ts';

const SAVE_WAIT_MS = 500;

type Parts = Draft & {
  subscribe(changed: () => void): () => void;
  /** Puts back what was written, if a message sent before is looked at. */
  endWalk(): void;
  /** Waits for the files that are on their way. */
  settle(): Promise<void>;
};
/** The copy of a new session that the host keeps, for any client to go on with, and the ones it is filled from. */
export function draftKeeper({ host, catalog, state, set, subscribe, endWalk, settle }: Parts, agents: AgentChoice, places: PlaceChoice) {
  let saveTimer: ReturnType<typeof setTimeout> | undefined;
  let saved = '';
  let visits = 0;

  const draftPlan = (): NewSessionDraftPlan => {
    const { place, picked, side, worktree, name, agent } = state();
    return {
      workspaceKind: place === undefined ? 'none' : place.kind === 'project' ? 'newProject' : place.kind,
      ...(place?.kind === 'folder' && { folder: place.folder }),
      ...(place?.kind === 'repo' && { repo: place.repo }),
      ...(place?.kind === 'project' && { newProject: place.name }),
      ...(places.wanted() ?? { worktree, worktreeName: name || undefined, branch: picked, startFrom: side }),
      agent,
      options: agents.options(),
    };
  };
  const content = () => {
    const { text, quote, files: attached, references } = state();
    const ready = attached.flatMap(({ name, size, copy }) => (copy === undefined ? [] : [{ id: copy.id, name, path: copy.path, size }]));
    return { text: quoted(quote, text), files: ready, references: references.map(draftReference), plan: draftPlan() };
  };
  /** Keeps what is written on the host, for any client to go on with; a draft left empty is deleted. */
  const saveDraft = async () => {
    clearTimeout(saveTimer);
    const { draftId } = state();
    if (written(state()) === false) {
      set({ draftId: undefined });
      if (draftId !== undefined) await host.ask('deleteNewDraft', { draftId });
      return;
    }
    const draft = content();
    if (draft.text.trim() === '' && draft.files.length === 0) return; // its files are still on their way
    const id = draftId ?? crypto.randomUUID(); // named here, so that two saves in a row are of one draft
    const before = saved;
    saved = JSON.stringify(draft);
    set({ draftId: id });
    try {
      await host.ask('saveNewDraft', { draftId: id, ...draft });
    } catch (error) {
      saved = before;
      throw error;
    }
  };
  const blank = () => {
    endWalk();
    clearTimeout(saveTimer);
    places.clear();
    set(unwritten);
  };
  /** Keeps the draft on the host and starts a blank one; one that could not be kept stays here. */
  const leave = async () => {
    if (state().sending) return;
    await saveDraft();
    blank();
  };
  /** The screen of a new session is open until what it gives is called. What is written then goes to the host, and the next one begins blank; one that could not be kept whole stays here. */
  const show = () => {
    const visit = ++visits;
    const settled = async () => {
      if (written(state()) === false) return;
      await settle();
      if (visit !== visits || state().sending) return;
      const saving = saveDraft();
      const { draftId } = state();
      await saving;
      if (visit === visits && draftId !== undefined && draftId === state().draftId && state().files.every(({ copy }) => copy !== undefined)) blank();
    };
    return () => void settled().catch(() => {}); // it is still here
  };
  const fill = async (plan: NewSessionDraftPlan) => {
    if (plan.agent !== undefined && (catalog.state().offers === undefined || found(catalog.state(), plan.agent))) agents.choose(plan.agent, plan.options ?? {});
    const wants = { worktree: plan.worktree, worktreeName: plan.worktreeName, branch: plan.branch, startFrom: plan.startFrom };
    if (plan.workspaceKind === 'folder' && plan.folder !== undefined) await places.chooseFolder(plan.folder, wants);
    if (plan.workspaceKind === 'repo' && plan.repo !== undefined) await places.chooseRepo(plan.repo, wants);
    if (plan.workspaceKind === 'newProject' && plan.newProject !== undefined) await places.chooseNewProject(plan.newProject);
    if (plan.workspaceKind === 'scratch') places.chooseScratch();
  };

  subscribe(() => {
    if (state().draftId === undefined || JSON.stringify(content()) === saved) return;
    clearTimeout(saveTimer);
    saveTimer = setTimeout(() => void saveDraft().catch(() => {}), SAVE_WAIT_MS); // the text is still here, and the next change saves it again
  });

  const discard = async () => {
    const { draftId } = state();
    blank();
    if (draftId !== undefined) await host.ask('deleteNewDraft', { draftId });
  };

  return {
    save: saveDraft,
    show,
    blank,
    /** Throws away what is written, and the copy on the host. */
    discard,
    /** Deletes one kept on the host; the one being written goes with its copy, or it would be saved again. */
    remove: async (draftId: string) => void (draftId === state().draftId ? await discard() : await host.ask('deleteNewDraft', { draftId })),
    /** Keeps again one that was deleted. */
    putBack: async ({ id, text, files, references, plan }: NewSessionDraft) => void (await host.ask('saveNewDraft', { draftId: id, text, files, references, plan })),
    /** Goes on with a draft kept on the host; what was being written is kept there too. */
    open: async (draft: NewSessionDraft) => {
      if (draft.id === state().draftId || state().sending) return;
      await leave();
      saved = '';
      set({ ...unquoted(draft.text), references: draft.references.flatMap(referenceOf), draftId: draft.id, files: draft.files.map(({ id, name, size, path }) => attachedAt(id, name, path, size)) });
      await fill(draft.plan);
    },
    /** Puts back the plan of a session that was cancelled before its agent answered, over what is written now. */
    restore: async (plan: PlanRequest) => {
      endWalk();
      const message = splitMessage(plan.text);
      const { text, quote, files: attached, references } = state();
      const words = quote === undefined ? unquoted(message.text) : { text: message.text, quote };
      set({
        quote: words.quote,
        text: text === '' ? words.text : `${words.text}\n${text}`,
        files: [...message.files, ...attached],
        references: [...(plan.references ?? []), ...references],
        problem: undefined,
      });
      await fill(draftOf(plan));
    },
  };
}
