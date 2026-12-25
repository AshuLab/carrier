import type { ChatCommand, ChatOption, NewSessionDraftPlan, PlanRequest, Reference, WorkspaceInfo } from '../connection/protocol.ts';
import { Disconnected, Refused } from '../connection/service.ts';
import { choose, chooseAll, shownOptions, type Chosen } from './agent-options.ts';
import { attachments, messageWith, splitMessage, uploading, type AttachedFile } from './attachments.ts';
import type { Catalog, CatalogState } from './catalog.ts';
import { quoted, referencesIn } from './composing.ts';
import { draftOf, draftReference, referenceOf } from './drafts.ts';
import type { HostConnection } from './host.ts';
import type { NewSessionDraft } from './sessions.ts';
import { store } from './store.ts';
import { branchChange, hasOrigin, offersWorktree, projectAt, projectOfClone, startPoint, worktreeClash, type Side } from './workspace.ts';

const NAME_WAIT_MS = 400;
const SAVE_WAIT_MS = 500;

/** Where the session will work. Choosing one makes nothing: the host clones, makes and cuts when the first message is sent. */
export type Place =
  | { kind: 'folder'; folder: string }
  | { kind: 'repo'; repo: string; folder: string; toClone: boolean }
  | { kind: 'project'; name: string; folder: string }
  | { kind: 'scratch' };

export type NewSessionState = {
  place?: Place;
  /** What the place is as a repository; absent while it is read, and for a place that does not exist yet. */
  info?: WorkspaceInfo;
  placeProblem?: Error;
  /** GitHub has more branches than the ones listed. */
  branchesPartial: boolean;
  /** The branch the person picked, as it is listed (`origin/…` for a remote one), and the side they chose for it. */
  picked?: string;
  side?: Side;
  worktree: boolean;
  /** The worktree's name, the part after `carrier/`. */
  name: string;
  nameState: 'suggesting' | 'checking' | 'free' | 'problem';
  /** Why the name cannot be used, in the host's words. */
  nameReason?: string;
  fetching: boolean;
  /** `origin` could not be reached when the place was chosen, so the remote branches can be old. */
  unreachable: boolean;
  fetchProblem?: Error;
  agent?: string;
  offered: { options: ChatOption[]; commands: ChatCommand[] };
  chosen: Chosen;
  loadingOptions: boolean;
  optionsProblem?: Error;
  text: string;
  files: AttachedFile[];
  /** The sessions and agents picked with `@`; only the ones the text still names are sent. */
  references: Reference[];
  /** What the message answers to, sent over it. */
  quote?: string;
  /** The draft kept on the host that this one is. */
  draftId?: string;
  sending: boolean;
  problem?: Error;
};
type Wanted = Pick<NewSessionDraftPlan, 'worktree' | 'worktreeName' | 'branch' | 'startFrom'>;

const nowhere = {
  place: undefined, info: undefined, placeProblem: undefined, branchesPartial: false, picked: undefined, side: undefined, worktree: false, name: '', nameState: 'free', nameReason: undefined,
  fetching: false, unreachable: false, fetchProblem: undefined,
} satisfies Partial<NewSessionState>;
const unwritten = { text: '', files: [], references: [], quote: undefined, draftId: undefined, problem: undefined } satisfies Partial<NewSessionState>;

const found = ({ offers }: CatalogState, agent: string | undefined) => offers?.agents.some((one) => one.name === agent && one.found) === true;
const toClone = ({ place }: NewSessionState) => place?.kind === 'repo' && place.toClone;
const written = ({ text, files }: NewSessionState) => text.trim() !== '' || files.length > 0;

/** Where the worktree would be cut from; undefined with none asked for, or until a branch is picked. */
export const startOf = (state: NewSessionState, catalog: CatalogState) =>
  state.worktree && state.info !== undefined ? startPoint(state.info, { picked: state.picked, side: state.side, setting: catalog.settings?.worktreeStart ?? 'remote', toClone: toClone(state) }) : undefined;

export function canSend(state: NewSessionState, catalog: CatalogState): boolean {
  if (state.sending || written(state) === false || found(catalog, state.agent) === false) return false;
  if (state.files.some((file) => file.copy === undefined)) return false;
  if (state.place === undefined || (state.place.kind === 'scratch' && catalog.offers?.scratch !== true)) return false;
  return state.worktree === false || (startOf(state, catalog) !== undefined && state.nameState !== 'problem' && (state.name !== '' || toClone(state)));
}

/** The session that is being written: where it works, its agent and its first message. Nothing exists on the host until `send`, which sends all of it as one plan. */
export function newSessionStore(host: HostConnection, catalog: Catalog) {
  const { state, set, subscribe } = store<NewSessionState>({ ...nowhere, ...unwritten, offered: { options: [], commands: [] }, chosen: {}, loadingOptions: false, sending: false });
  const files = attachments(host, () => state().files, (next) => set({ files: next }));
  const kept = new Map<string, NewSessionState['offered']>();

  /** Changes with the place, the name, the fetch and the agent: an answer about the one before is of no use. */
  const turn = { place: 0, name: 0, fetch: 0, agent: 0 };
  /** What a draft or a cancelled session says of a place that is not read yet. */
  let wanted: Wanted | undefined;
  /** What to choose of the agent once it says what it offers. */
  let wantedOptions: Chosen | undefined;
  let optionsRead = Promise.resolve();
  let nameTimer: ReturnType<typeof setTimeout> | undefined;
  let saveTimer: ReturnType<typeof setTimeout> | undefined;
  let saved = '';

  // The agent

  /** What a session starts with: the project's own agent and what goes with it, over what the host says for every session. */
  const usual = () => {
    const { settings, projects, info } = catalog.state();
    const { place } = state();
    const own = (place?.kind === 'folder' || place?.kind === 'repo') ? projectAt(projects, place.folder, info?.home ?? '')?.defaults : undefined;
    const { agent = '', model = '', effort = '', access = {} } = settings?.newSession ?? {};
    return { own, start: own?.agent === undefined ? { agent, model, effort, access } : { agent: own.agent, model: own.model ?? '', effort: own.effort ?? '', access: { ...access, ...own.access } } };
  };
  const chooseAgent = (agent: string, options?: Chosen) => {
    const asked = ++turn.agent;
    const { start } = usual();
    const own = start.agent === agent ? Object.fromEntries(Object.entries({ model: start.model, effort: start.effort }).filter(([, value]) => value !== '')) : {};
    const wants = options ?? { ...start.access, ...own };
    const known = kept.get(agent);
    wantedOptions = known === undefined ? wants : undefined;
    set({ agent, offered: known ?? { options: [], commands: [] }, chosen: known === undefined ? {} : chooseAll(known.options, wants), loadingOptions: known === undefined, optionsProblem: undefined });
    optionsRead = (async () => {
      try {
        const offered = await host.ask('agentOptions', { agent }); // starts the agent on the host, so it can take a while
        kept.set(agent, offered);
        if (asked !== turn.agent) return;
        const chosen = chooseAll(offered.options, wantedOptions ?? state().chosen);
        wantedOptions = undefined;
        set({ offered, chosen, loadingOptions: false });
      } catch (error) {
        if (asked === turn.agent) set({ loadingOptions: false, ...(known === undefined && { optionsProblem: error as Error }) });
      }
    })();
  };
  /** An agent that can work: the one there is, else the host's own, else the first. */
  const checkAgent = () => {
    const now = catalog.state();
    if (now.offers === undefined || found(now, state().agent)) return;
    const next = [usual().start.agent, ...now.offers.agents.map((agent) => agent.name)].find((agent) => found(now, agent));
    if (next !== undefined) return chooseAgent(next);
    turn.agent++;
    wantedOptions = undefined;
    set({ agent: undefined, offered: { options: [], commands: [] }, chosen: {}, loadingOptions: false, optionsProblem: undefined });
  };

  // The worktree

  const checkName = async (asked: number, folder: string, name: string) => {
    try {
      const { valid, free, reason } = await host.ask('checkName', { folder, name });
      if (asked === turn.name) set(valid && free ? { nameState: 'free' } : { nameState: 'problem', nameReason: reason });
    } catch (error) {
      if (asked === turn.name) set({ nameState: 'problem', nameReason: (error as Error).message });
    }
  };
  const setName = (name: string) => {
    const asked = ++turn.name;
    clearTimeout(nameTimer);
    const folder = state().info?.folder;
    // a repository that is not cloned has nothing to check it against: the host does when it is
    set({ name, nameReason: undefined, nameState: toClone(state()) || folder === undefined ? 'free' : 'checking' });
    if (state().nameState === 'checking') nameTimer = setTimeout(() => void checkName(asked, folder!, name), NAME_WAIT_MS);
  };
  /** Another free name; a repository that is not cloned gets one from the host when it is. */
  const rollName = async () => {
    const asked = ++turn.name;
    clearTimeout(nameTimer);
    const folder = state().info?.folder;
    if (folder === undefined || toClone(state())) return set({ name: '', nameState: 'free', nameReason: undefined });
    set({ nameState: 'suggesting', nameReason: undefined });
    try {
      const { name } = await host.ask('suggestName', { folder });
      if (asked === turn.name) set({ name, nameState: 'free' });
    } catch (error) {
      if (asked === turn.name) set({ nameState: 'problem', nameReason: (error as Error).message });
    }
  };
  const useWorktree = async (on: boolean) => {
    if (on && offersWorktree(state().info) === false) return;
    set({ worktree: on });
    if (on && state().name === '') await rollName();
  };

  // The place

  const goTo = (place: Place | undefined, wants?: Wanted) => {
    wanted = wants;
    turn.name++;
    turn.fetch++;
    clearTimeout(nameTimer);
    set({ ...nowhere, place });
    return ++turn.place;
  };
  const fetchBranches = async (ifStale: boolean) => {
    const { info, fetching } = state();
    if (info === undefined || fetching || toClone(state())) return;
    const asked = ++turn.fetch;
    set({ fetching: true, fetchProblem: undefined });
    try {
      const fresh = await host.ask('fetch', { folder: info.folder, ifStale });
      if (asked === turn.fetch) set({ info: fresh, fetching: false, unreachable: false });
    } catch (error) {
      if (asked === turn.fetch) set({ fetching: false, ...(ifStale ? { unreachable: true } : { fetchProblem: error as Error }) });
    }
  };
  /** The place is read: what was wanted of it, else what the project and the host say. */
  const arrive = async (info: WorkspaceInfo, more: Partial<NewSessionState> = {}) => {
    set({ info, ...more });
    if (toClone(state()) === false && hasOrigin(info)) void fetchBranches(true);
    const wants = wanted;
    wanted = undefined;
    if (wants !== undefined) {
      set({ picked: wants.branch, side: wants.startFrom });
      if (wants.worktree !== true || offersWorktree(info) === false) return;
      set({ worktree: true });
      if (wants.worktreeName) return setName(wants.worktreeName);
      return rollName();
    }
    const { own } = usual();
    if (own?.agent !== undefined && found(catalog.state(), own.agent)) chooseAgent(own.agent);
    const base = own?.baseBranch;
    if (base !== undefined && info.branches.some((branch) => branch.name === base || branch.name === `origin/${base}`)) set({ picked: base });
    if (own?.workIn === undefined ? catalog.state().settings?.newSession.workIn === 'newWorktree' : own.workIn === 'worktree') await useWorktree(true);
  };
  const chooseFolder = async (folder: string, wants?: Wanted): Promise<void> => {
    const asked = goTo({ kind: 'folder', folder }, wants);
    try {
      const info = await host.ask('workspace', { folder });
      if (asked !== turn.place) return;
      const { projects, info: at } = catalog.state();
      const repo = info.repo && `${info.repo.owner}/${info.repo.name}`;
      if (projectAt(projects, folder, at?.home ?? '') === undefined) {
        const project = projectOfClone(projects, repo);
        if (project !== undefined) return await chooseFolder(project.path, wants);
        const clash = worktreeClash(projects, info.folder, repo);
        if (clash !== undefined) return set({ placeProblem: new Refused(`The worktrees of ${clash.project} already use the folder ${clash.directory}`, 'worktree.folderShared', clash) });
      }
      await arrive(info);
    } catch (error) {
      if (asked === turn.place) set({ placeProblem: error as Error });
    }
  };
  /** The folder where the host clones and makes projects. */
  const projectsFolder = async () => (catalog.state().info ?? (await host.ask('hostInfo', {}))).projectsFolder;
  const chooseRepo = async (repo: string, wants?: Wanted) => {
    const asked = goTo({ kind: 'repo', repo, folder: '', toClone: true }, wants);
    try {
      const folder = `${await projectsFolder()}/${repo}`;
      if (asked !== turn.place) return;
      set({ place: { kind: 'repo', repo, folder, toClone: true } });
      const there = await host.ask('workspace', { folder }).catch((error: unknown) => {
        if (error instanceof Refused) return undefined; // it is not cloned
        throw error;
      });
      if (asked !== turn.place) return;
      if (there !== undefined) return await arrive(there, { place: { kind: 'repo', repo, folder, toClone: false } });
      const { default: main, branches, hasMore } = await host.ask('repoBranches', { repo });
      if (asked !== turn.place) return;
      const names = branches.includes(main) ? branches : [main, ...branches];
      await arrive(
        { folder, git: true, bare: false, linkedWorktree: false, repo: null, branch: main, defaultBranch: main, dirty: 0, branches: names.map((name) => ({ name, remote: false })), fetchedAt: null },
        { branchesPartial: hasMore },
      );
    } catch (error) {
      if (asked === turn.place) set({ placeProblem: error as Error });
    }
  };
  const chooseNewProject = async (name: string) => {
    const asked = goTo({ kind: 'project', name, folder: '' });
    try {
      const folder = `${await projectsFolder()}/local/${name}`;
      if (asked === turn.place) set({ place: { kind: 'project', name, folder } });
    } catch (error) {
      if (asked === turn.place) set({ placeProblem: error as Error });
    }
  };
  const chooseScratch = () => void goTo({ kind: 'scratch' });
  /** Reads again a place that could not be read. */
  const retryPlace = async () => {
    const { place } = state();
    if (place?.kind === 'folder') await chooseFolder(place.folder, wanted);
    if (place?.kind === 'repo') await chooseRepo(place.repo, wanted);
    if (place?.kind === 'project') await chooseNewProject(place.name);
  };

  // The draft

  const draftPlan = (): NewSessionDraftPlan => {
    const { place, picked, side, worktree, name, agent, chosen } = state();
    return {
      workspaceKind: place === undefined ? 'none' : place.kind === 'project' ? 'newProject' : place.kind,
      ...(place?.kind === 'folder' && { folder: place.folder }),
      ...(place?.kind === 'repo' && { repo: place.repo }),
      ...(place?.kind === 'project' && { newProject: place.name }),
      ...(wanted ?? { worktree, worktreeName: name || undefined, branch: picked, startFrom: side }),
      agent,
      options: wantedOptions ?? chosen,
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
    clearTimeout(saveTimer);
    goTo(undefined);
    set(unwritten);
  };
  /** Keeps the draft on the host and starts a blank one; one that could not be kept stays here. */
  const leave = async () => {
    if (state().sending) return;
    await saveDraft();
    blank();
  };
  const fill = async (plan: NewSessionDraftPlan) => {
    if (plan.agent !== undefined && (catalog.state().offers === undefined || found(catalog.state(), plan.agent))) chooseAgent(plan.agent, plan.options ?? {});
    const wants = { worktree: plan.worktree, worktreeName: plan.worktreeName, branch: plan.branch, startFrom: plan.startFrom };
    if (plan.workspaceKind === 'folder' && plan.folder !== undefined) await chooseFolder(plan.folder, wants);
    if (plan.workspaceKind === 'repo' && plan.repo !== undefined) await chooseRepo(plan.repo, wants);
    if (plan.workspaceKind === 'newProject' && plan.newProject !== undefined) await chooseNewProject(plan.newProject);
    if (plan.workspaceKind === 'scratch') chooseScratch();
  };

  subscribe(() => {
    if (state().draftId === undefined || JSON.stringify(content()) === saved) return;
    clearTimeout(saveTimer);
    saveTimer = setTimeout(() => void saveDraft().catch(() => {}), SAVE_WAIT_MS); // the text is still here, and the next change saves it again
  });

  const onCatalog = () => {
    checkAgent();
    const { placeProblem, optionsProblem, agent } = state();
    if (host.state().status !== 'connected') return;
    if (placeProblem instanceof Disconnected) void retryPlace();
    if (optionsProblem instanceof Disconnected && agent !== undefined) chooseAgent(agent, wantedOptions);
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

    chooseFolder: (folder: string) => chooseFolder(folder),
    chooseRepo: (repo: string) => chooseRepo(repo),
    chooseNewProject,
    chooseScratch,
    retryPlace,
    useWorktree,
    setName,
    rollName,
    /** Picks a branch, and for a worktree the side it starts from. */
    chooseBranch: (picked: string, side?: Side) => set({ picked, side }),
    fetchNow: () => fetchBranches(false),

    chooseAgent: (agent: string) => chooseAgent(agent),
    chooseOption: (option: string, value: string) => set({ chosen: choose(state().offered.options, state().chosen, option, value) }),
    options: () => shownOptions(state().offered.options, state().chosen),

    setText: (text: string) => set({ text }),
    setQuote: (quote: string | undefined) => set({ quote }),
    /** Keeps what the words `reference.token` of the text name. */
    pick: (reference: Reference) => set({ references: [...state().references.filter(({ token }) => token !== reference.token), reference] }),
    files,

    saveDraft,
    leave,
    /** Goes on with a draft kept on the host; what was being written is kept there too. */
    openDraft: async (draft: NewSessionDraft) => {
      if (draft.id === state().draftId || state().sending) return;
      await leave();
      saved = '';
      set({ text: draft.text, references: draft.references.flatMap(referenceOf), draftId: draft.id, files: draft.files.map(({ id, name, size, path }) => ({ id, name, size, sent: size, copy: { id, path } })) });
      await fill(draft.plan);
    },
    /** Puts back the plan of a session that was cancelled before its agent answered, over what is written now. */
    restore: async (plan: PlanRequest) => {
      const message = splitMessage(plan.text);
      const { text, files: attached, references } = state();
      set({
        text: text === '' ? message.text : `${message.text}\n${text}`,
        files: [...message.files, ...attached],
        references: [...(plan.references ?? []), ...references],
        problem: undefined,
      });
      await fill(draftOf(plan));
    },

    /**
     * Opens the session. It answers at once and the host prepares it, which its conversation tells. The draft is then blank; `typedSince` is what was written while it was being sent.
     * Undefined when it was not opened: `problem` says why and nothing of the draft is lost.
     */
    send: async (): Promise<{ sessionId: string; message: string; typedSince: string } | undefined> => {
      if (canSend(state(), catalog.state()) === false) return undefined;
      set({ sending: true, problem: undefined });
      const typed = state().text;
      try {
        await Promise.all([files.settle(), optionsRead]); // what the agent starts with is known once it says what it offers
        const { place, info, picked, name, chosen, files: attached, references, quote, agent } = state();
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
            agent, text: message,
            ...(Object.keys(chosen).length > 0 && { options: chosen }),
            ...(named.length > 0 && { references: named }),
            ...(branch !== undefined && { branch }),
            ...(start !== undefined && { worktree: { ...(name !== '' && { name }), ...(start.side !== undefined && { startFrom: start.side }) } }),
          },
        });
        const { text, draftId } = state();
        const typedSince = text === typed ? '' : text.startsWith(typed) ? text.slice(typed.length).trim() : text;
        if (draftId !== undefined) host.ask('deleteNewDraft', { draftId }).catch(() => {}); // it stays in the list, where the person can delete it
        blank();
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
