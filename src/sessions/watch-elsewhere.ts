import { createScopedLogger } from '@ashulab/universal-logger';
import type { Clock } from '../orchestration/clock.ts';
import type { AllowedHost } from './allowed-hosts.ts';
import type { AskHost, OtherHosts } from './other-hosts.ts';
import { HostUnreachable, RequestRefused } from './remote-host.ts';
import { ChatRefused } from './runner.ts';

const log = createScopedLogger('sessions');

/** The first pause before a host that failed is tried again, doubled at each failure up to the last. */
export const FIRST_RETRY_MS = 1000;
export const LAST_RETRY_MS = 60_000;
/** The least between two reads of a host that keeps saying its sessions changed. */
export const READ_GAP_MS = 1000;

type Watch = {
  host: AllowedHost;
  connection?: Awaited<ReturnType<OtherHosts['watch']>>;
  /** The pause before a host that failed is tried again. */
  timer?: () => void;
  /** A read held back by READ_GAP_MS. */
  held?: () => void;
  reading: boolean;
  again: boolean;
  failures: number;
  readAt: number;
  openedAt: number;
};

/**
 * One connection to each host with an answer still to come, kept while there is one: `read` runs when it opens and when that host says its sessions changed.
 * A host that fails, whatever the reason, is tried again with growing pauses.
 */
export function watchHosts({ clock, hosts, waiting, read, gone }: {
  clock: Clock;
  hosts: OtherHosts;
  /** The ids of the hosts with an answer still to come. */
  waiting: () => string[];
  read: (host: AllowedHost, ask: AskHost) => Promise<void>;
  /** The person removed the permission to use that host. */
  gone: (serverId: string) => void;
}) {
  const watches = new Map<string, Watch>();
  let listTimer: (() => void) | undefined;
  let stopped = false;

  const current = (watch: Watch) => watches.get(watch.host.serverId) === watch;

  const cancel = (watch: Watch) => {
    watch.timer?.();
    watch.held?.();
    watch.timer = watch.held = undefined;
  };

  const drop = (serverId: string) => {
    const watch = watches.get(serverId);
    if (watch === undefined) return;
    watches.delete(serverId);
    cancel(watch);
    watch.connection?.close();
  };

  /** A connection that held starts the pauses again; one that a host drops at once does not, or it would be opened every second for ever. */
  const lost = (watch: Watch) => {
    if (clock.now() - watch.openedAt >= LAST_RETRY_MS) watch.failures = 0;
    watch.openedAt = Infinity;
  };
  const retry = (watch: Watch) => {
    watch.held?.(); // a read held back waits for the pause too
    watch.held = undefined;
    watch.timer ??= clock.after(Math.min(FIRST_RETRY_MS * 2 ** watch.failures++, LAST_RETRY_MS), async () => {
      watch.timer = undefined;
      void go(watch);
    });
  };
  /** Reads once READ_GAP_MS passed since the last read began. */
  const soon = (watch: Watch) => {
    if (watch.timer !== undefined || watch.held !== undefined) return;
    const wait = watch.readAt + READ_GAP_MS - clock.now();
    if (wait <= 0) return void go(watch);
    watch.held = clock.after(wait, async () => {
      watch.held = undefined;
      void go(watch);
    });
  };

  const go = async (watch: Watch): Promise<void> => {
    if (watch.reading) {
      watch.again = true;
      return;
    }
    cancel(watch);
    watch.reading = true;
    watch.again = false;
    watch.readAt = clock.now();
    try {
      let connection = watch.connection;
      if (connection === undefined) {
        const opened = await hosts.watch(watch.host, () => {
          if (current(watch)) soon(watch);
        });
        if (current(watch) === false) return opened.close();
        watch.connection = connection = opened;
        watch.openedAt = clock.now();
        void opened.closed.then(() => {
          if (watch.connection !== opened) return;
          watch.connection = undefined;
          if (current(watch) === false) return;
          lost(watch);
          retry(watch);
        });
      }
      const { ask } = connection;
      // a reply that comes after the watch ended (a stop, a removed permission) is not acted on
      await read(watch.host, async (cmd, shape, fields) => {
        const reply = await ask(cmd, shape, fields);
        if (current(watch) === false) throw new HostUnreachable('unreachable');
        return reply;
      });
    } catch (error) {
      if (current(watch) === false) return;
      lost(watch);
      const message = `waiting for an answer from "${watch.host.name}" failed and is tried again`;
      // a host that is off, refuses or answers badly is expected, and said once; anything else is a fault of this server
      if (error instanceof ChatRefused === false && error instanceof HostUnreachable === false && error instanceof RequestRefused === false) log.error(message, error);
      else if (watch.failures === 0) log.warn(message, error);
      const failed = watch.connection;
      watch.connection = undefined;
      failed?.close();
      retry(watch);
    } finally {
      watch.reading = false;
    }
    // only after the read is over: `soon` may start the next one now
    if (watch.again && current(watch)) soon(watch);
  };

  /** Makes the connections match what is waited for; the host named `read` is read now, for a session it was just asked to create. */
  const sync = (readNow?: string): void => {
    if (stopped) return;
    const wanted = new Set(waiting());
    for (const serverId of watches.keys()) if (wanted.has(serverId) === false) drop(serverId);
    // nothing pending: the list is not even read
    if (wanted.size === 0) return;
    let allowed: AllowedHost[];
    try {
      allowed = hosts.allowed();
    } catch (error) {
      if (error instanceof ChatRefused === false) throw error;
      // nothing is ended over a list that cannot be read; it is read again later
      listTimer ??= clock.after(LAST_RETRY_MS, async () => {
        listTimer = undefined;
        sync();
      });
      return;
    }
    for (const serverId of wanted) {
      const host = allowed.find((other) => other.serverId === serverId);
      let watch = watches.get(serverId);
      // a new token or address is tried at once
      if (watch !== undefined && (host === undefined || watch.host.address !== host.address || watch.host.token !== host.token)) {
        drop(serverId);
        watch = undefined;
      }
      if (host === undefined) gone(serverId);
      else if (watch === undefined) {
        const made: Watch = { host, reading: false, again: false, failures: 0, readAt: -Infinity, openedAt: Infinity };
        watches.set(serverId, made);
        void go(made);
      } else if (serverId === readNow) {
        watch.readAt = -Infinity; // also the read that follows one already running
        void go(watch);
      }
    }
  };

  return {
    sync,
    stop() {
      stopped = true;
      listTimer?.();
      for (const serverId of watches.keys()) drop(serverId);
    },
  };
}
