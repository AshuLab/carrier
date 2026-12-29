import { createScopedLogger } from '@ashulab/universal-logger';
import type { TextParams } from '../orchestration/text-params.ts';
import type { Cleanup } from './cleanup.ts';
import type { DictationsFile } from './dictations.ts';
import type { PictureOf } from './github-picture.ts';
import type { HostRecord, HostsFile } from './hosts.ts';
import type { lookAtPrograms } from './programs.ts';
import { MachineRefused } from './refused.ts';
import { machineRequest, type MachineRequest } from './requests.ts';
import type { Sharing } from './sharing.ts';

const log = createScopedLogger('machine');

export type MachineReply = { ok: true; data: unknown } | { ok: false; error: string; code?: string; params?: TextParams };
type Done = Record<string, never>;
/** What each request is answered with. */
export type MachineReplies = {
  startFleet: Done;
  programs: Awaited<ReturnType<typeof lookAtPrograms>>;
  places: Record<'folder' | 'logs' | 'startLog', { path: string; exists: boolean }>;
  showFile: Done;
  openFile: { opened: boolean };
  sharing: Sharing;
  startSharing: Sharing;
  stopSharing: Sharing;
  keepSharing: Sharing;
  /** The token another device shows, and the link of the code with it in. */
  sharingToken: { token: string; link: string | null };
  renewSharingToken: Done;
  blockDevice: Sharing;
  allowDevice: Sharing;
  /** As a `data:` address; null when there is none. */
  githubPicture: { picture: string | null };
  listHosts: { hosts: HostRecord[] };
  addHost: HostRecord;
  editHost: HostRecord;
  removeHost: Done;
  allowHost: Done;
  dictations: ReturnType<DictationsFile['read']>;
  recordDictation: ReturnType<DictationsFile['record']>;
  deleteDictation: Done;
  resetDictationStatistics: Done;
  addDictationAudio: Done;
  /** `bytes` is how long all of it is. */
  dictationAudio: { sound: string; bytes: number };
  deleteDictationAudio: Done;
  cleanupModels: { models: string[] };
  cleanUp: { text: string };
};
type Handlers = { [Command in keyof MachineReplies]: (request: Extract<MachineRequest, { cmd: Command }>) => MachineReplies[Command] | Promise<MachineReplies[Command]> };

/** What does the work: starting programs and changing the files of `carrier server` are the command line's. */
export type MachinePorts = {
  startFleet(): Promise<void>;
  programs(): Promise<MachineReplies['programs']>;
  places(): MachineReplies['places'];
  showFile(path: string): Promise<void>;
  openFile(path: string): Promise<MachineReplies['openFile']>;
  sharing: { status(): Promise<Sharing>; start(): Promise<void>; stop(): Promise<void>; keep(on: boolean): Promise<void>; token(): Promise<MachineReplies['sharingToken']>; renewToken(): void; block(device: string): void; allow(device: string): void };
  githubPicture(of: PictureOf): Promise<string | null>;
  hosts: HostsFile;
  /** Asks the sessions service of `on`, a host or `local`, to use another host. */
  allowHost(on: string, host: { name: string; address: string; serverId: string; token?: string }): Promise<void>;
  dictations: DictationsFile;
  cleanup: Cleanup;
};

/** Answers a front-end's requests. What starts or stops something runs once for two clicks. */
export function machineAnswers({ startFleet, programs, places, showFile, openFile, githubPicture, sharing, hosts, allowHost, dictations, cleanup }: MachinePorts) {
  const running = new Map<string, Promise<void>>();
  const once = (name: string, act: () => Promise<void>) => {
    const now = running.get(name) ?? act().finally(() => running.delete(name));
    running.set(name, now);
    return now;
  };
  const handlers: Handlers = {
    startFleet: () => once('fleet', startFleet).then(() => ({})),
    programs,
    places,
    showFile: ({ path }) => showFile(path).then(() => ({})),
    openFile: ({ path }) => openFile(path),
    sharing: sharing.status,
    startSharing: () => once('start', sharing.start).then(sharing.status),
    stopSharing: () => once('stop', sharing.stop).then(sharing.status),
    keepSharing: ({ on }) => once('keep', () => sharing.keep(on)).then(sharing.status),
    sharingToken: sharing.token,
    renewSharingToken: () => (sharing.renewToken(), {}),
    blockDevice: ({ device }) => (sharing.block(device), sharing.status()),
    allowDevice: ({ device }) => (sharing.allow(device), sharing.status()),
    githubPicture: async ({ of }) => ({ picture: await githubPicture(of) }),
    listHosts: () => ({ hosts: hosts.list() }),
    addHost: hosts.add,
    editHost: hosts.edit,
    removeHost: (request) => (hosts.remove(request), {}),
    allowHost: async ({ on, hostId, serverId }) => {
      const host = hosts.reach(hostId);
      if (host === undefined) throw new MachineRefused('That host is not in the list any more', 'host.unknown');
      const { url: address, ...rest } = host;
      await allowHost(on, { ...rest, address, serverId });
      return {};
    },
    dictations: dictations.read,
    recordDictation: (request) => dictations.record(request),
    deleteDictation: ({ dictationId }) => (dictations.remove(dictationId), {}),
    resetDictationStatistics: () => (dictations.resetStatistics(), {}),
    addDictationAudio: ({ dictationId, sound }) => (dictations.addAudio(dictationId, sound), {}),
    dictationAudio: ({ dictationId, from }) => dictations.readAudio(dictationId, from),
    deleteDictationAudio: ({ days }) => (dictations.clearAudio(days), {}),
    cleanupModels: async ({ server }) => ({ models: await cleanup.models(server) }),
    cleanUp: async (request) => ({ text: await cleanup.run(request) }),
  };
  return async (body: string): Promise<MachineReply> => {
    let asked: unknown;
    try {
      asked = JSON.parse(body);
    } catch {
      asked = undefined;
    }
    const request = machineRequest.safeParse(asked);
    if (request.success === false) return { ok: false, error: 'invalid request', code: 'request.invalid' };
    try {
      const handler = handlers[request.data.cmd] as (request: MachineRequest) => unknown;
      return { ok: true, data: await handler(request.data) };
    } catch (error) {
      if (error instanceof MachineRefused) return { ok: false, error: error.message, ...(error.code !== undefined && { code: error.code, params: error.params }) };
      log.error(`the machine request ${request.data.cmd} failed`, error);
      return { ok: false, error: (error as Error).message };
    }
  };
}
export type MachineAnswers = ReturnType<typeof machineAnswers>;
