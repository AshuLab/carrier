import { mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname } from 'node:path';

/** What a running `carrier server` says of itself, in `<folder>/server/server.json`, so `start`, `stop` and `status` (and the app) find it without asking the port. */
export type ServerState = { pid: number; host: string; port: number; startedAt: number; serverId: string; version: string };

export function writeServerState(path: string, state: ServerState) {
  mkdirSync(dirname(path), { recursive: true, mode: 0o700 });
  writeFileSync(path, JSON.stringify(state) + '\n', { mode: 0o600 });
}

export function removeServerState(path: string, pid = process.pid) {
  if (readServerState(path)?.pid === pid) rmSync(path, { force: true });
}

/** The state file as written; undefined when there is none or it is not one (a file that holds something else is left alone, never an error). */
export function readServerState(path: string): ServerState | undefined {
  try {
    const value = JSON.parse(readFileSync(path, 'utf8')) as Partial<ServerState>;
    const ok = Number.isInteger(value.pid) && typeof value.host === 'string' && Number.isInteger(value.port) && typeof value.startedAt === 'number' && typeof value.serverId === 'string' && typeof value.version === 'string';
    return ok ? (value as ServerState) : undefined;
  } catch {
    return undefined;
  }
}

/** Whether a process with this pid is alive (it answers signal 0, or exists but is another user's). */
export function isAlive(pid: number): boolean {
  try {
    process.kill(pid, 0);
    return true;
  } catch (error) {
    return (error as NodeJS.ErrnoException).code === 'EPERM';
  }
}

/** The state of a server that is running: the file's, when its process is alive. A file left by a process that died is not a running server. */
export function runningServer(path: string): ServerState | undefined {
  const state = readServerState(path);
  return state !== undefined && isAlive(state.pid) ? state : undefined;
}
