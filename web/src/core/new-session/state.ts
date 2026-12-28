import type { ChatCommand, ChatOption, NewSessionDraftPlan, Reference, WorkspaceInfo } from '../../../../src/client/connection/protocol.ts';
import type { Catalog, CatalogState } from '../../../../src/client/host/catalog.ts';
import type { HostConnection } from '../../../../src/client/host/host.ts';
import type { Chosen } from '../../../../src/client/message/agent-options.ts';
import type { AttachedFile } from '../../../../src/client/message/attachments.ts';
import { startPoint, type Side } from '../projects/workspace.ts';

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
/** What a draft or a cancelled session says of a place that is not read yet. */
export type Wanted = Pick<NewSessionDraftPlan, 'worktree' | 'worktreeName' | 'branch' | 'startFrom'>;

export const nowhere = {
  place: undefined, info: undefined, placeProblem: undefined, branchesPartial: false, picked: undefined, side: undefined, worktree: false, name: '', nameState: 'free', nameReason: undefined,
  fetching: false, unreachable: false, fetchProblem: undefined,
} satisfies Partial<NewSessionState>;
export const unwritten = { text: '', files: [], references: [], quote: undefined, draftId: undefined, problem: undefined } satisfies Partial<NewSessionState>;

export const found = ({ offers }: CatalogState, agent: string | undefined) => offers?.agents.some((one) => one.name === agent && one.found) === true;
export const toClone = ({ place }: NewSessionState) => place?.kind === 'repo' && place.toClone;
export const written = ({ text, files }: NewSessionState) => text.trim() !== '' || files.length > 0;

/** Where the worktree would be cut from; undefined with none asked for, or until a branch is picked. */
export const startOf = (state: NewSessionState, catalog: CatalogState) =>
  state.worktree && state.info !== undefined ? startPoint(state.info, { picked: state.picked, side: state.side, setting: catalog.settings?.worktreeStart ?? 'remote', toClone: toClone(state) }) : undefined;

export function canSend(state: NewSessionState, catalog: CatalogState): boolean {
  if (state.sending || written(state) === false || found(catalog, state.agent) === false) return false;
  if (state.files.some((file) => file.copy === undefined)) return false;
  if (state.place === undefined || (state.place.kind === 'scratch' && catalog.offers?.scratch !== true)) return false;
  return state.worktree === false || (startOf(state, catalog) !== undefined && state.nameState !== 'problem' && (state.name !== '' || toClone(state)));
}

/** What each part of a new session works on. */
export type Draft = { host: HostConnection; catalog: Catalog; state: () => NewSessionState; set: (changes: Partial<NewSessionState>) => void };
