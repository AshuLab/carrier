import { randomUUID } from 'node:crypto';
import { mkdirSync, readFileSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { dirname } from 'node:path';
import { z } from 'zod';
import { serverIdPathOf, sessionsPlacesOf } from '../config/places.ts';
import { readServerId } from '../connection/access/identity.ts';
import { type ConnectHost, HostUnreachable, type UnreachableReason } from './remote-host.ts';
import { ChatRefused } from './runner.ts';

const host = z.strictObject({ serverId: z.guid(), name: z.string(), address: z.string(), token: z.string().optional() });
const file = z.strictObject({ hosts: z.array(host) });

/** A host this server may use (ADR 0120). Its token never leaves the sessions service. */
export type AllowedHost = z.infer<typeof host>;

export const unreachableRefusals: Record<UnreachableReason, () => ChatRefused> = {
  unreachable: () => new ChatRefused('host.unreachable', 'That host does not answer at this address'),
  token: () => new ChatRefused('host.token', 'That host refused the token'),
  blocked: () => new ChatRefused('host.blocked', 'That host has blocked this server'),
  unanswered: () => new ChatRefused('host.unanswered', 'That host could not check who this server is: its Tailscale did not answer'),
  down: () => new ChatRefused('host.down', 'That host answers, but its sessions service is not running'),
  incompatible: () => new ChatRefused('host.incompatible', 'That host runs a version of Carrier that does not fit this one; update both'),
};

export const otherServer = () => new ChatRefused('host.otherServer', 'That address answers as another server');
const itself = () => new ChatRefused('host.itself', 'That host is this server itself');

/**
 * The hosts this server may use, in a file only its user can read, read again at each call.
 * `read` and `onChange` are for the rest of the sessions service; `requests` are what a client asks, and no reply of theirs holds a token.
 */
export function createAllowedHosts({ folder, connect }: { folder: string; connect: ConnectHost }) {
  const path = sessionsPlacesOf(folder).allowedHosts;
  const listeners = new Set<() => void>();
  /** The hosts being tried now, by try: one the person removes meanwhile is not kept when it answers. */
  const trying = new Map<symbol, string>();

  const read = (): AllowedHost[] => {
    try {
      return file.parse(JSON.parse(readFileSync(path, 'utf8'))).hosts;
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code === 'ENOENT') return [];
      // nothing of the error: a JSON one quotes the file, which holds tokens
      throw new ChatRefused('host.listUnreadable', `${path} cannot be read as the list of allowed hosts; fix it or delete it`, { path });
    }
  };

  const write = (hosts: AllowedHost[]) => {
    const temporary = `${path}.${process.pid}.${randomUUID()}.tmp`;
    mkdirSync(dirname(path), { recursive: true });
    try {
      writeFileSync(temporary, `${JSON.stringify({ hosts }, null, 2)}\n`, { mode: 0o600 });
      renameSync(temporary, path);
    } finally {
      rmSync(temporary, { force: true });
    }
    for (const listener of listeners) listener();
  };

  const listed = () => ({ hosts: read().map(({ serverId, name, address, token }) => ({ serverId, name, address, hasToken: token !== undefined })) });

  return {
    read,
    onChange(listener: () => void) {
      listeners.add(listener);
      return () => void listeners.delete(listener);
    },
    requests: {
      allowedHosts: listed,
      /** Tries the host first, and keeps it only when it answers as the server that was named. */
      async allowHost({ name, address, serverId, token }: AllowedHost) {
        const own = readServerId(serverIdPathOf(folder));
        if (serverId === own) throw itself();
        const attempt = Symbol();
        trying.set(attempt, serverId);
        const connection = await connect({ address, token }).catch((error: unknown) => {
          trying.delete(attempt);
          throw error instanceof HostUnreachable ? unreachableRefusals[error.reason]() : error;
        });
        connection.close();
        const wanted = trying.delete(attempt);
        if (connection.serverId === own) throw itself();
        if (connection.serverId !== serverId) throw otherServer();
        if (wanted) write([...read().filter((kept) => kept.serverId !== serverId), { serverId, name, address, token }]);
        return listed();
      },
      removeAllowedHost({ serverId }: { serverId: string }) {
        for (const [attempt, tried] of trying) if (tried === serverId) trying.delete(attempt);
        const hosts = read();
        const left = hosts.filter((kept) => kept.serverId !== serverId);
        if (left.length < hosts.length) write(left);
        return listed();
      },
    },
  };
}
