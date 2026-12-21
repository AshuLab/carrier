import { mkdirSync, readFileSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { dirname } from 'node:path';
import type { RemoteDevice } from './tailscale.ts';

// Which devices use the remote connection, and which ones are kept out (ADR 0109). Two files under `<folder>/server`, each with one writer: the running server writes `devices.json`, and the
// commands of this machine (`carrier server block|allow`) write `blocked.json`, which the running server reads again by itself. No request of the remote connection reads or changes either.

/** A device as the server last saw it; `connectedAt` is there while it is connected. `token` says it came in with the token and not as an own device. */
export type SeenDevice = { id: string; name: string; dnsName: string | null; address: string | null; os: string | null; token: boolean; connectedAt: number | null; lastSeenAt: number };
export type BlockedDevice = { id: string; name: string; address: string | null; blockedAt: number };

/** Every client that arrives through this machine itself (an SSH tunnel): nothing tells one from another, so they are one entry, which cannot be blocked. */
export const tunnelId = 'tunnel';
/** How long a device that does not connect stays in the list. */
export const RECENT_MS = 7 * 86_400_000;

function writeWhole(path: string, value: unknown) {
  mkdirSync(dirname(path), { recursive: true, mode: 0o700 });
  const temporary = `${path}.${process.pid}.tmp`;
  try {
    writeFileSync(temporary, `${JSON.stringify(value)}\n`, { mode: 0o600 });
    renameSync(temporary, path);
  } finally {
    rmSync(temporary, { force: true });
  }
}

const text = (value: unknown): value is string => typeof value === 'string';
const textOrNull = (value: unknown): value is string | null => value === null || typeof value === 'string';

function isSeen(value: unknown): value is SeenDevice {
  const d = value as Partial<SeenDevice> | null;
  return typeof d === 'object' && d !== null && text(d.id) && text(d.name) && textOrNull(d.dnsName) && textOrNull(d.address) && textOrNull(d.os) && typeof d.token === 'boolean' && (d.connectedAt === null || typeof d.connectedAt === 'number') && typeof d.lastSeenAt === 'number';
}

function isBlocked(value: unknown): value is BlockedDevice {
  const d = value as Partial<BlockedDevice> | null;
  return typeof d === 'object' && d !== null && text(d.id) && text(d.name) && textOrNull(d.address) && typeof d.blockedAt === 'number';
}

/** The blocked devices; none when there is no file. A file that holds something else throws: reading it as empty would let every blocked device in. */
export function readBlocked(path: string): BlockedDevice[] {
  let raw: string;
  try {
    raw = readFileSync(path, 'utf8');
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code === 'ENOENT') return [];
    throw error;
  }
  let value: unknown;
  try {
    value = JSON.parse(raw);
  } catch {
    value = undefined;
  }
  if (Array.isArray(value) === false || value.every(isBlocked) === false) throw new Error(`${path} does not hold a list of blocked devices; fix it, or delete it to allow every device again`);
  return value;
}

export function blockDevice(path: string, device: Omit<BlockedDevice, 'blockedAt'>, now = Date.now()) {
  writeWhole(path, [...readBlocked(path).filter((known) => known.id !== device.id), { id: device.id, name: device.name, address: device.address, blockedAt: now }]);
}

export function allowDevice(path: string, id: string) {
  writeWhole(path, readBlocked(path).filter((known) => known.id !== id));
}

/** Whether a device is kept out: by its id in Tailscale, or by its address when either side has only that (Tailscale did not answer). */
export const isBlockedDevice = (blocked: BlockedDevice[], device: { id: string; address: string | null }): boolean =>
  blocked.some((known) => known.id === device.id || (known.address === device.address && (device.id === device.address || known.id === known.address)));

/**
 * The devices the server's file has, as they stand now: with no server running (`running` false) none is connected, whatever a server that died left written. Those not seen for `RECENT_MS` are left out.
 * It is a list for a person to look at, so a file that cannot be read is an empty one.
 */
export function readDevices(path: string, { running, now = Date.now() }: { running: boolean; now?: number }): SeenDevice[] {
  let value: unknown;
  try {
    value = JSON.parse(readFileSync(path, 'utf8'));
  } catch {
    return [];
  }
  if (Array.isArray(value) === false) return [];
  return value.filter(isSeen)
    .map((device) => (running ? device : { ...device, connectedAt: null }))
    .filter((device) => device.connectedAt !== null || (device.id !== tunnelId && now - device.lastSeenAt < RECENT_MS));
}

/** What the running server knows of its devices, written whole on each change. A device counts as connected while it has at least one connection. */
export function deviceLog(path: string, { now = Date.now, failed = () => {} }: { now?: () => number; failed?: (error: unknown) => void } = {}) {
  const seen = new Map(readDevices(path, { running: false, now: now() }).map((device) => [device.id, device]));
  const open = new Map<string, number>();
  const save = () => {
    for (const [id, device] of seen) if (device.connectedAt === null && (id === tunnelId || now() - device.lastSeenAt >= RECENT_MS)) seen.delete(id);
    try {
      writeWhole(path, [...seen.values()]);
    } catch (error) {
      failed(error); // a list that cannot be written does not end a connection
    }
  };
  return {
    /** The server is open: whoever one that died left written as connected is not. Not before, since a second server that finds the port taken must not touch the list of the first. */
    start: save,
    /** Notes a connection of `device` (undefined: through this machine) and returns what to call when it ends. */
    connected(device: RemoteDevice | undefined): () => void {
      const id = device?.id ?? tunnelId;
      const count = open.get(id) ?? 0;
      open.set(id, count + 1);
      seen.set(id, {
        id, name: device?.name ?? '', dnsName: device?.dnsName ?? null, address: device?.address ?? null, os: device?.os ?? null, token: device?.own !== true,
        connectedAt: count > 0 ? (seen.get(id)?.connectedAt ?? now()) : now(), lastSeenAt: now(),
      });
      save();
      let ended = false;
      return () => {
        if (ended) return;
        ended = true;
        const left = (open.get(id) ?? 1) - 1;
        if (left > 0) return void open.set(id, left);
        open.delete(id);
        const device = seen.get(id);
        if (device !== undefined) seen.set(id, { ...device, connectedAt: null, lastSeenAt: now() });
        save();
      };
    },
    /** The server is ending: whoever is connected was seen now. */
    stop() {
      for (const [id, device] of seen) if (device.connectedAt !== null) seen.set(id, { ...device, connectedAt: null, lastSeenAt: now() });
      save();
    },
  };
}
