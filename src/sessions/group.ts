import { spawn } from 'node:child_process';
import { accessSync, constants } from 'node:fs';
import { createInterface } from 'node:readline';
import { resolveBinary } from '../harnesses/common.ts';

/** The binary to run for a chat agent: `command` when it is a path, else `command` or `fallback` looked up on the path. Throws when there is none. */
export const resolveAgentBinary = (fallback: string, command: string | undefined, env: NodeJS.ProcessEnv) => {
  if (command?.includes('/')) return accessSync(command, constants.X_OK), command;
  return resolveBinary(command ?? fallback, env.PATH);
};

/** SIGTERM to the agent's whole group (the agent process and the servers it started), SIGKILL if it is still there after a few seconds. */
export async function endGroup(pid: number) {
  const send = (signal: NodeJS.Signals) => {
    try {
      process.kill(-pid, signal);
      return true;
    } catch {
      return false; // the group is gone
    }
  };
  if (!send('SIGTERM')) return;
  for (let i = 0; i < 30; i++) {
    await new Promise((resolve) => setTimeout(resolve, 100));
    if (!send(0 as never)) return;
  }
  send('SIGKILL');
}

/** The lines of an agent's process that speaks JSON-RPC over stdio. */
export type LineTransport = {
  pid?: number;
  write(line: string): void;
  onLine(listener: (line: string) => void): void;
  /** Called once, when the process has ended or could not be started. */
  onExit(listener: () => void): void;
};

/** Starts an agent as the leader of its own process group. */
export function spawnLines(binary: string, { cwd, env, args }: { cwd: string; env: NodeJS.ProcessEnv; args: string[] }): LineTransport {
  const child = spawn(binary, args, { cwd, env, stdio: ['pipe', 'pipe', 'pipe'], detached: true });
  child.stderr.resume(); // drained and never read: while a login is missing it can hold the URL of the sign-in
  child.stdin.on('error', () => {}); // a write after the process ended; `onExit` reports the end
  const lines = createInterface({ input: child.stdout });
  return {
    pid: child.pid,
    write: (line) => void child.stdin.write(`${line}\n`),
    onLine: (listener) => void lines.on('line', listener),
    onExit(listener) {
      let called = false;
      const once = () => called || ((called = true), listener());
      child.once('error', once);
      child.once('close', once);
    },
  };
}
