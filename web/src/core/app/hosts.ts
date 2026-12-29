import type { AskMachine } from '../../connection/machine.ts';
import type { HostRecord } from '../../../../src/client/connection/protocol.ts';
import type { OpenTransport } from '../../../../src/client/connection/transport.ts';
import { saver } from '../../../../src/client/base/saver.ts';
import type { HostCopies, OfflineCopies } from '../../../../src/client/base/copies.ts';
import { store } from '../../../../src/client/base/store.ts';
import { conversations } from '../chat/conversations.ts';
import type { Memory } from '../base/memory.ts';
import { projectImages } from '../projects/icon-images.ts';
import { newSessionStore } from '../new-session/new-session.ts';
import { startNow } from '../new-session/start-now.ts';
import { sessionActions } from '../sessions/actions.ts';
import { owedMarks } from '../sessions/owed.ts';
import { usageStore } from '../usage/usage.ts';
import { sessionsStore } from '../../../../src/client/sessions/sessions.ts';
import { catalogStore } from '../../../../src/client/host/catalog.ts';
import { hostConnection } from '../../../../src/client/host/host.ts';

/** This machine, which is always the first host. */
export const LOCAL = 'local';

/** A host and everything the app has of it. A session is named by its host and its id. */
export type Host = ReturnType<typeof hostParts> & {
  id: string;
  /** What is kept of it; absent for this machine. */
  record?: HostRecord;
  /** The host before it that is the same server, reached another way: this one is shown only in its list. */
  sameAs?: string;
};
export type HostsState = { hosts: Host[]; /** Why the list could not be read. */ problem?: Error };

function hostParts(open: OpenTransport, memory: Memory, copies?: HostCopies) {
  const connection = hostConnection(open);
  const catalog = catalogStore(connection);
  const sessions = sessionsStore(connection, copies);
  const owed = owedMarks(connection, sessions);
  const usage = usageStore(connection);
  const parts = {
    connection,
    usage,
    catalog,
    sessions,
    owed,
    images: projectImages(connection),
    sessionActions: sessionActions(connection, sessions, owed),
    newSession: newSessionStore(connection, catalog, memory),
    conversations: conversations(connection, memory, () => void usage.checkAgain(), copies),
  };
  return {
    ...parts,
    start: () => {
      sessions.start();
      owed.start();
      catalog.start();
      parts.newSession.start();
      connection.start();
    },
    stop: () => {
      parts.newSession.stop();
      catalog.stop();
      owed.stop();
      usage.stop();
      sessions.stop();
      connection.stop();
    },
    /** Starts a session in a folder with a first message, leaving alone the one being written. */
    startNow: (folder: string, text: string) => startNow(connection, catalog, memory, folder, text),
    /** Keeps on the host what is written and not sent, before the page goes. */
    saveDrafts: () => Promise.allSettled([parts.newSession.saveDraft(), parts.conversations.saveDrafts()]),
  };
}

/** The host each one repeats, by the id its server says. */
function repeated(hosts: Host[]): Host[] {
  const first = new Map<string, string>();
  return hosts.map((host) => {
    const { sameAs: _, ...rest } = host;
    const serverId = host.catalog.state().info?.serverId;
    if (typeof serverId !== 'string') return rest;
    const same = first.get(serverId);
    if (same === undefined) first.set(serverId, host.id);
    return same === undefined ? rest : { ...rest, sameAs: same };
  });
}

/** Every host this client uses, each connected all the time: this machine and the ones the person added. */
export function hostsStore({ ask, openLocal, openHost, memory, copies }: { ask: AskMachine; openLocal: OpenTransport; openHost: (hostId: string) => OpenTransport; memory: Memory; /** What is kept of each to read with no connection. */ copies?: OfflineCopies }) {
  const local: Host = { id: LOCAL, ...hostParts(openLocal, memory, copies?.of(LOCAL)) };
  const { state, set, subscribe } = store<HostsState>({ hosts: [local] });
  const unwatch = new Map<string, () => void>();

  const telling = new Set<string>();
  /** Keeps who a host says it is, to know it while it does not answer. */
  const keepId = async ({ id, record, catalog }: Host) => {
    const serverId = catalog.state().info?.serverId;
    if (record === undefined || typeof serverId !== 'string' || record.serverId === serverId || telling.has(id)) return;
    telling.add(id);
    try {
      await ask('editHost', { hostId: id, serverId });
      await read();
    } catch {
      // not kept: it is told again the next time the host says something
    } finally {
      telling.delete(id);
    }
  };
  const mark = () => {
    for (const host of state().hosts) void keepId(host);
    const next = repeated(state().hosts);
    if (next.some(({ sameAs }, at) => sameAs !== state().hosts[at]!.sameAs)) set({ hosts: next });
  };
  const begin = (host: Host) => {
    unwatch.set(host.id, host.catalog.subscribe(mark));
    host.start();
    return host;
  };
  const end = (host: Host) => {
    unwatch.get(host.id)?.();
    unwatch.delete(host.id);
    host.stop();
  };
  const read = async () => {
    try {
      const { hosts: records } = await ask('listHosts', {});
      const before = new Map(state().hosts.map((host) => [host.id, host]));
      const next = records.map((record): Host => {
        const host = before.get(record.id);
        before.delete(record.id);
        return host === undefined ? begin({ id: record.id, record, ...hostParts(openHost(record.id), memory, copies?.of(record.id)) }) : { ...host, record };
      });
      before.delete(LOCAL);
      for (const gone of before.values()) {
        end(gone);
        copies?.of(gone.id).drop();
      }
      set({ hosts: repeated([local, ...next]), problem: undefined });
    } catch (error) {
      set({ problem: error as Error });
    }
  };
  const changes = saver(() => void read());
  const find = (hostId: string) => state().hosts.find(({ id }) => id === hostId);

  return {
    state,
    subscribe,
    changes,
    find,
    start: () => {
      begin(local);
      return read();
    },
    stop: () => {
      for (const host of state().hosts) end(host);
    },
    /** Reads the list again: another tab can have changed it. */
    refresh: read,
    /** Adds a server that answers. */
    add: (fields: Parameters<typeof ask<'addHost'>>[1]) => changes.save('add', () => ask('addHost', fields)),
    edit: async (hostId: string, fields: Omit<Parameters<typeof ask<'editHost'>>[1], 'hostId'>) => {
      const saved = await changes.save(hostId, () => ask('editHost', { hostId, ...fields }));
      if (saved !== undefined && (fields.address !== undefined || fields.token !== undefined)) find(hostId)?.connection.again();
      return saved;
    },
    remove: (hostId: string) => changes.save(hostId, () => ask('removeHost', { hostId })),
    /** Lets the agents of `on` use another host, which has to answer as `serverId`. Rejects with why not. */
    allow: (on: string, hostId: string, serverId: string) => ask('allowHost', { on: on as typeof LOCAL, hostId, serverId }),
    saveDrafts: () => Promise.allSettled(state().hosts.map((host) => host.saveDrafts())),
  };
}
export type Hosts = ReturnType<typeof hostsStore>;

/** The hosts whose sessions and projects are shown. */
export const shownHosts = (hosts: Host[]) => hosts.filter(({ sameAs }) => sameAs === undefined);

/** Where a new session starts: the host that is wanted; one that does not answer gives way to this machine, else to the first that does. */
export function hostForNewSession(hosts: Host[], wanted: string): string | undefined {
  const answering = shownHosts(hosts).filter(({ connection }) => connection.state().status === 'connected').map(({ id }) => id);
  return answering.includes(wanted) ? wanted : answering[0]; // this machine is the first of the list
}
