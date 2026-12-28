import type { SessionsReplies } from '../../../../src/client/connection/protocol.ts';
import { Refused } from '../../../../src/client/connection/service.ts';
import { oneAtATime, store } from '../../../../src/client/base/store.ts';
import type { Memory } from '../base/memory.ts';
import type { HostConnection } from '../../../../src/client/host/host.ts';
import { keepExplorer, keptExplorer } from './kept.ts';
import { sessionFiles } from './readings.ts';
import { changedRows, foldersOf, nameOf, parentOf, treeRows, treeStep, type Changes, type Folder, type TreeKey, type TreeRow } from './tree.ts';
import { noVisits, step, visit, type FilePlace, type Visits } from './visits.ts';

export type FileTab = 'file' | 'changes';
export type ExplorerState = {
  isOpen: boolean;
  root?: SessionsReplies['sessionRoot'];
  folders: Record<string, Folder>;
  expanded: string[];
  changes?: Changes;
  changedOnly: boolean;
  /** Whether what programs make (`node_modules` and the like) is listed. */
  showGenerated: boolean;
  selected?: string;
  visits: Visits;
  tab?: FileTab;
  file?: SessionsReplies['sessionFile'];
  diff?: SessionsReplies['sessionDiff'];
  /** The person asked to see a file that can hold a secret. */
  secret: boolean;
  /** The file changed while it was looked at. */
  fileChanged: boolean;
  problem?: Refused;
  fileProblem?: Refused;
};
const unread = { file: undefined, diff: undefined, secret: false, fileChanged: false, fileProblem: undefined } satisfies Partial<ExplorerState>;

export const shownPlace = ({ visits }: ExplorerState): FilePlace | undefined => visits.places[visits.at];
export const changeOfShown = (state: ExplorerState) => state.changes?.files.find(({ path }) => path === shownPlace(state)?.path);
/** A file that changed has two tabs, and one that was deleted only its changes to show. */
export function shownTab(state: ExplorerState): FileTab {
  const change = changeOfShown(state);
  return change === undefined ? 'file' : (state.tab ?? (change.status === 'D' ? 'changes' : 'file'));
}
export const explorerRows = ({ changedOnly, root, changes, folders, expanded }: ExplorerState): TreeRow[] =>
  changedOnly && root?.tracked === true ? (changes === undefined ? [] : changedRows(changes)) : treeRows(folders, new Set(expanded), changes?.files);

/** The files of a session: its tree, the one that is shown and where the person was before. All of it is read again when the host says that something changed. */
export function fileExplorer(host: HostConnection, sessionId: string, memory: Memory) {
  const files = sessionFiles(host, sessionId);
  const { shown, ...kept } = keptExplorer(memory, sessionId);
  const { state, set, subscribe } = store<ExplorerState>({ ...kept, ...unread, folders: {}, changedOnly: false, showGenerated: false, selected: shown?.path, visits: shown === undefined ? noVisits : visit(noVisits, shown) });
  let unfollow: (() => void) | undefined;

  const keep = () => {
    const { isOpen, expanded, tab } = state();
    keepExplorer(memory, sessionId, { isOpen, expanded, shown: shownPlace(state()), tab });
  };
  /** Runs a read; without a connection the connection says it, and all is read again when it is back. */
  const tell = async (read: () => Promise<void>, refused: (error: Refused) => void) => {
    try {
      await read();
    } catch (error) {
      if (error instanceof Refused) refused(error);
    }
  };
  const readFolder = (path: string): Promise<void> => {
    const { showGenerated } = state();
    return tell(
      async () => {
        const folder = await files.askFolder(path, showGenerated);
        if (showGenerated === state().showGenerated) set({ folders: { ...state().folders, [path]: folder } });
      },
      (problem) => {
        const { [path]: _, ...folders } = state().folders;
        const isGone = path !== '' && (problem.code === 'folder.missing' || problem.code === 'folder.notDirectory');
        set({ folders, expanded: state().expanded.filter((one) => one !== path), ...(isGone === false && { problem }) });
      },
    );
  };
  const readShown = async () => {
    const place = shownPlace(state());
    if (place === undefined) return;
    if (place.folder) return readFolder(place.path);
    const { secret } = state();
    const isCurrent = () => shownPlace(state())?.path === place.path && state().secret === secret;
    const refused = (fileProblem: Refused) => void (isCurrent() && set({ fileProblem }));
    await tell(async () => {
      const file = await files.askFile(place.path, secret);
      if (isCurrent() === false) return;
      const before = state().file;
      const isOther = before !== undefined && 'rev' in before && 'rev' in file && before.rev !== file.rev;
      set({ file, fileProblem: undefined, ...(isOther && shownTab(state()) === 'file' && { fileChanged: true }) });
    }, refused);
    if (isCurrent() && shownTab(state()) === 'changes') {
      await tell(async () => {
        const diff = await files.askDiff(place.path, secret);
        if (isCurrent()) set({ diff });
      }, refused);
    }
  };
  const readChanges = async () => {
    if (state().root?.tracked !== true) return set({ changes: undefined });
    await tell(async () => set({ changes: await files.askChanges() }), (problem) => set({ problem }));
  };
  const readAll = oneAtATime(async () => {
    let root: ExplorerState['root'];
    const refused = (problem: Refused) => set({ problem: problem.code === 'session.preparationUnfinished' ? undefined : problem }); // its folder is not there yet, which the conversation tells
    await tell(async () => void (root = await files.askRoot()), refused);
    if (root === undefined) return;
    set({ root, problem: undefined });
    await Promise.all([readChanges(), ...['', ...state().expanded].map(readFolder)]);
    await readShown();
  });

  const expand = async (paths: string[]) => {
    const fresh = paths.filter((path) => state().expanded.includes(path) === false);
    set({ expanded: [...state().expanded, ...fresh], problem: undefined });
    await Promise.all(fresh.map(readFolder));
  };
  const show = async (place: FilePlace, visits = visit(state().visits, place)) => {
    const before = shownPlace(state());
    const isOther = before?.path !== place.path || before.folder !== place.folder;
    // going through the changes, the next file opens on its own
    set({ visits, selected: place.path || undefined, ...(isOther && { ...unread, tab: state().tab === 'changes' ? 'changes' : undefined }) });
    await expand(place.folder && place.path !== '' ? [...foldersOf(place.path), place.path] : foldersOf(place.path));
    keep();
    if (place.folder === false) await readShown();
  };
  const toggle = async (path: string) => {
    set({ selected: path });
    if (state().expanded.includes(path)) set({ expanded: state().expanded.filter((one) => one !== path) });
    else await expand([path]);
    keep();
  };
  const move = async (by: 1 | -1) => {
    const visits = step(state().visits, by);
    const place = visits.places[visits.at];
    if (visits.at !== state().visits.at && place !== undefined) await show(place, visits);
  };

  return {
    state,
    subscribe,
    files,
    start: () => void (unfollow ??= host.follow(`files:${sessionId}`, () => void readAll())),
    stop: () => {
      unfollow?.();
      unfollow = undefined;
    },
    /** Reads it again while it is followed, as when its folder is ready. */
    refresh: () => void (unfollow !== undefined && readAll()),
    setOpen: (isOpen: boolean) => {
      set({ isOpen });
      keep();
    },
    setChangedOnly: (changedOnly: boolean) => set({ changedOnly }),
    setShowGenerated: async (showGenerated: boolean) => {
      set({ showGenerated });
      await readAll();
    },
    toggle,
    /** Shows a file or a folder, with the folders above it open. */
    show: (path: string, folder = false) => show({ path, folder }),
    /** Goes to what a link of the conversation names, also inside a folder that is not listed. */
    reveal: async (path: string, { line, folder = false }: { line?: number; folder?: boolean } = {}) => {
      set({ isOpen: true, changedOnly: false });
      await show({ path, folder, line });
      const isListed = foldersOf(path).every((above) => state().folders[parentOf(above)]?.entries.some(({ name }) => name === nameOf(above)) !== false);
      if (isListed === false && state().showGenerated === false) {
        set({ showGenerated: true });
        await expand(foldersOf(path));
        await readAll();
      }
    },
    close: () => {
      set({ ...unread, tab: undefined, visits: noVisits });
      keep();
    },
    back: () => move(-1),
    forward: () => move(1),
    /** The person saw that the file changed. */
    dismissChange: () => set({ fileChanged: false }),
    chooseTab: async (tab: FileTab) => {
      set({ tab, ...(tab === 'changes' && { fileChanged: false }) });
      keep();
      await readShown();
    },
    /** Shows a file the host holds back because it can have a secret. */
    showSecret: async () => {
      set({ ...unread, secret: true });
      await readShown();
    },
    /** A key in the rows on screen, which are others while files are searched. */
    press: async (key: TreeKey, rows = explorerRows(state())) => {
      const next = treeStep(key, rows, state().selected);
      if (next === undefined) return;
      if ('select' in next) set({ selected: next.select });
      else if ('toggle' in next) await toggle(next.toggle);
      else await show({ path: next.show, folder: false });
    },
  };
}
export type FileExplorer = ReturnType<typeof fileExplorer>;
