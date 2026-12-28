import { hostname } from 'node:os';
import { createScopedLogger } from '@ashulab/universal-logger';
import type { z } from 'zod';
import type { Clock } from '../orchestration/clock.ts';
import { type AllowedHost, otherServer, unreachableRefusals } from './allowed-hosts.ts';
import { type ConnectHost, type HostConnection, HostUnreachable, RequestRefused } from './remote-host.ts';
import { ChatRefused } from './runner.ts';

const log = createScopedLogger('sessions');

/** How long another host has to be connected to and answer: under every MCP tool timeout. */
export const hostBoundMs = 10_000;

/** One request to the other host, its reply held to a shape because it is external input. */
export type AskHost = <T>(cmd: string, shape: z.ZodType<T>, fields?: Record<string, unknown>) => Promise<T>;

/** The hosts an agent of this server names besides this one, and how they are asked. */
export type OtherHosts = ReturnType<typeof createOtherHosts>;

export function createOtherHosts({
  clock,
  allowed = () => [],
  connect = async () => {
    throw new HostUnreachable('unreachable');
  },
  name = hostname(),
  ownId = () => null,
}: {
  clock: Clock;
  allowed?: () => AllowedHost[];
  connect?: ConnectHost;
  /** What this host is called. */
  name?: string;
  /** This server's id, or null while `carrier server` never ran here. */
  ownId?: () => string | null;
}) {
  const readable = (): AllowedHost[] | undefined => {
    try {
      return allowed();
    } catch (error) {
      log.warn('the list of allowed hosts cannot be read', error);
      return undefined;
    }
  };

  /** The allowed hosts for an agent: a list that cannot be read is refused without the path of the file, which holds their tokens. */
  const list = (): AllowedHost[] => {
    const hosts = readable();
    if (hosts === undefined) throw new ChatRefused('host.listUnavailable', 'The list of the other hosts this server may use cannot be read; only this host can be used until the person fixes it');
    return hosts;
  };

  /** Whether `host` is this one: left out, its id, or its name when no allowed host has it too. */
  const isOwn = (host: string | undefined) => {
    if (host === undefined || host === ownId()) return true;
    if (host !== name) return false;
    // an unreadable list hides a namesake, and this host still answers to its name
    const ids = (readable() ?? [])
      .filter((other) => other.name === host)
      .map((other) => other.serverId)
      .join(', ');
    if (ids !== '') throw new ChatRefused('host.ambiguousWithOwn', `This host and another are both named "${host}"; leave host out for this one, or repeat the call with the id of the other as host: ${ids}`, { host, ids });
    return true;
  };

  /** The allowed host `host` names, by name or id; undefined for this one. */
  const find = (host: string | undefined): AllowedHost | undefined => {
    if (isOwn(host)) return undefined;
    const hosts = list();
    const byId = hosts.find((other) => other.serverId === host);
    if (byId !== undefined) return byId;
    const named = hosts.filter((other) => other.name === host);
    if (named.length > 1) {
      const ids = named.map((other) => other.serverId).join(', ');
      throw new ChatRefused('host.ambiguous', `Several hosts are named "${host}"; repeat the call with the id of one as host: ${ids}`, { host: host!, ids });
    }
    if (named[0] === undefined) throw new ChatRefused('host.notAllowed', `This server may not use a host named "${host}"; the person can allow it by naming it with @`, { host: host! });
    return named[0];
  };

  const within = <T>(ms: number, work: Promise<T>): Promise<T> => {
    let cancel = () => {};
    const late = new Promise<never>((_, reject) => (cancel = clock.after(ms, async () => reject(new HostUnreachable('unreachable')))));
    return Promise.race([work, late]).finally(() => cancel());
  };

  const refusalOf = (host: string, error: unknown) => {
    if (error instanceof RequestRefused) {
      const reason = error.code?.slice(0, 100) ?? 'no reason given';
      return new ChatRefused('host.refused', `"${host}" refused the request (${reason}); check it on that host`, { host, reason });
    }
    if (error instanceof HostUnreachable === false) return error;
    if (error.reason !== 'token') return unreachableRefusals[error.reason]();
    return new ChatRefused('host.tokenRenewed', `"${host}" refused its token; ask the person to name it with @ again, which sends the new one`, { host });
  };

  /** Connects to an allowed host, checks it is that server, lets `work` ask it and closes the connection when the answer is in. */
  const ask = async <T>(host: AllowedHost, work: (ask: AskHost) => Promise<T>, ms = hostBoundMs): Promise<T> => {
    let connection: HostConnection | undefined;
    let over = false;
    const run = async () => {
      const opened = await connect({ address: host.address, token: host.token });
      connection = opened;
      // too late: nobody waits for it, so nothing more is asked
      if (over) {
        opened.close();
        throw new HostUnreachable('unreachable');
      }
      if (opened.serverId !== host.serverId) throw otherServer();
      return work(async (cmd, shape, fields) => {
        const data = shape.safeParse(await opened.request(cmd, fields));
        if (data.success === false) throw new ChatRefused('host.badReply', `"${host.name}" answered with something this server does not understand`, { host: host.name });
        return data.data;
      });
    };
    try {
      return await within(ms, run());
    } catch (error) {
      throw refusalOf(host.name, error);
    } finally {
      over = true;
      connection?.close();
    }
  };

  return { name, allowed: list, isOwn, find, ask };
}
