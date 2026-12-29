import type { Reference } from '../../../../src/client/connection/protocol.ts';
import { Disconnected } from '../../../../src/client/connection/service.ts';
import { store } from '../../../../src/client/base/store.ts';
import type { Catalog } from '../../../../src/client/host/catalog.ts';
import type { HostConnection } from '../../../../src/client/host/host.ts';
import { choose, shownOptions } from '../../../../src/client/message/agent-options.ts';
import { attachments, messageWith, uploading } from '../../../../src/client/message/attachments.ts';
import { recall } from '../message/recall.ts';
import { quoted, referencesIn, unquoted } from '../../../../src/client/message/composing.ts';
import { branchChange, type Side } from '../projects/workspace.ts';
import { agentChoice } from './agent.ts';
import { draftKeeper } from './draft.ts';
import { newSessionPrompts } from './prompts.ts';
import { placeChoice } from './place.ts';
import { canSend, nowhere, startOf, unwritten, type NewSessionState } from './state.ts';
import { worktreeName } from './worktree-name.ts';

/** The session that is being written: where it works, its agent and its first message. Nothing exists on the host until `send`, which sends all of it as one plan. */
export function newSessionStore(host: HostConnection, catalog: Catalog, memory: Pick<Storage, 'getItem' | 'setItem'>) {
  const { state, set, subscribe } = store<NewSessionState>({ ...nowhere, ...unwritten, offered: { options: [], commands: [] }, chosen: {}, loadingOptions: false, sending: false });
  const files = attachments(host, () => state().files, (next) => set({ files: next }));
  const parts = { host, catalog, state, set };
  const agent = agentChoice(parts);
  const worktree = worktreeName(parts);
  const place = placeChoice(parts, agent, worktree);

  const prompts = newSessionPrompts(memory);
  const walk = recall({ content: () => ({ text: state().text, files: state().files }), put: set, sent: prompts.recent });
  subscribe(walk.follow);
  const draft = draftKeeper({ ...parts, state: () => ({ ...state(), ...walk.written() }), settle: files.settle, subscribe, endWalk: walk.cancel }, agent, place);

  const onCatalog = () => {
    agent.check();
    const { placeProblem, optionsProblem, agent: chosen } = state();
    if (host.state().status !== 'connected') return;
    if (placeProblem instanceof Disconnected) void place.retry();
    if (optionsProblem instanceof Disconnected && chosen !== undefined) agent.choose(chosen, agent.wanted());
  };
  let unsubscribe: (() => void) | undefined;

  return {
    state,
    subscribe,
    start: () => {
      unsubscribe ??= catalog.subscribe(onCatalog);
      onCatalog();
    },
    stop: () => {
      unsubscribe?.();
      unsubscribe = undefined;
    },

    /** With a branch, a worktree cut from it where the folder has it. */
    chooseFolder: (folder: string, branch?: string) => place.chooseFolder(folder, undefined, branch),
    chooseRepo: (repo: string) => place.chooseRepo(repo),
    chooseNewProject: place.chooseNewProject,
    chooseScratch: place.chooseScratch,
    retryPlace: place.retry,
    useWorktree: worktree.use,
    setName: worktree.set,
    rollName: worktree.roll,
    /** Picks a branch, and for a worktree the side it starts from. */
    chooseBranch: (picked: string, side?: Side) => set({ picked, side }),
    fetchNow: () => place.fetchBranches(false),

    chooseAgent: (name: string) => agent.choose(name),
    chooseOption: (option: string, value: string) => set({ chosen: choose(state().offered.options, state().chosen, option, value) }),
    options: () => shownOptions(state().offered.options, state().chosen),

    setText: (text: string) => set({ text }),
    /** The first messages of the sessions before, in the box. */
    walk,
    replace: (content: Pick<NewSessionState, 'text' | 'references'>) => set({ ...unquoted(content.text), references: content.references, files: [], problem: undefined }),
    setQuote: (quote: string | undefined) => set({ quote }),
    /** Keeps what the words `reference.token` of the text name. */
    pick: (reference: Reference) => set({ references: [...state().references.filter(({ token }) => token !== reference.token), reference] }),
    files,

    saveDraft: draft.save,
    show: draft.show,
    discard: draft.discard,
    openDraft: draft.open,
    deleteDraft: draft.remove,
    putBackDraft: draft.putBack,
    restore: draft.restore,

    /**
     * Opens the session. It answers at once and the host prepares it, which its conversation tells. The draft is then blank; `typedSince` is what was written while it was being sent.
     * Undefined when it was not opened: `problem` says why and nothing of the draft is lost.
     */
    send: async (): Promise<{ sessionId: string; message: string; typedSince: string } | undefined> => {
      if (canSend(state(), catalog.state()) === false) return undefined;
      set({ sending: true, problem: undefined });
      const typed = state().text;
      try {
        await Promise.all([files.settle(), agent.read()]); // what the agent starts with is known once it says what it offers
        const { place, info, picked, name, chosen, files: attached, references, quote, agent: agentName } = state();
        const failed = attached.find((file) => file.problem !== undefined);
        if (failed !== undefined) throw failed.problem;
        if (place === undefined || attached.some(uploading)) return undefined;
        const start = startOf(state(), catalog.state());
        const message = messageWith(quoted(quote, typed.trim()), attached);
        const branch = start?.branch ?? branchChange(info, picked);
        const named = referencesIn(message, references);
        const { session } = await host.ask('open', {
          plan: {
            workspace: place.kind === 'folder' ? { kind: 'folder', folder: place.folder } : place.kind === 'repo' ? { kind: 'repo', repo: place.repo } : place.kind === 'project' ? { kind: 'project', name: place.name } : { kind: 'scratch' },
            agent: agentName, text: message,
            ...(Object.keys(chosen).length > 0 && { options: chosen }),
            ...(named.length > 0 && { references: named }),
            ...(branch !== undefined && { branch }),
            ...(start !== undefined && { worktree: { ...(name !== '' && { name }), ...(start.side !== undefined && { startFrom: start.side }) } }),
          },
        });
        prompts.remember(message);
        const { text, draftId, files: now, quote: quoting } = state();
        const typedSince = text === typed ? '' : text.startsWith(typed) ? text.slice(typed.length).trim() : text;
        if (draftId !== undefined) host.ask('deleteNewDraft', { draftId }).catch(() => {}); // it stays in the list, where the person can delete it
        draft.blank();
        set({ files: now.filter((file) => attached.every(({ id }) => id !== file.id)), quote: quoting === quote ? undefined : quoting }); // added while it was being sent
        return { sessionId: session.id, message, typedSince };
      } catch (error) {
        set({ problem: error as Error });
        return undefined;
      } finally {
        set({ sending: false });
      }
    },
  };
}
export type NewSessionStore = ReturnType<typeof newSessionStore>;
