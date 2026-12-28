import { spawn } from 'node:child_process';
import { createInterface } from 'node:readline';
import type { AttachedReady, AttachedStart } from '../../../src/connection/web/attached.ts';

const START_MS = 20_000;
const STOP_MS = 3000;

export type Program = { command: string; args: string[]; env?: NodeJS.ProcessEnv };
export type Run = { url: string; ended: Promise<unknown>; stop: () => Promise<void> };

const readyOf = (line: string): AttachedReady | undefined => {
  try {
    const { port, code } = JSON.parse(line) as Partial<AttachedReady>;
    return Number.isInteger(port) && typeof code === 'string' && /^[0-9a-f]{64}$/.test(code) ? { port: port!, code } : undefined;
  } catch {
    return undefined;
  }
};

/** Starts `carrier web --attached` and gives its page once it is served. It ends by itself when this process does, since its input ends then. */
export async function runCarrier({ command, args, env }: Program, port: number, token: string): Promise<Run> {
  const child = spawn(command, [...args, 'web', '--attached', '--port', String(port)], { env, stdio: ['pipe', 'pipe', 'pipe'] });
  let said = '';
  child.stderr.setEncoding('utf8').on('data', (text: string) => (said = (said + text).slice(0, 2000)));
  child.stdin.on('error', () => {}); // it ended before it read; `ended` tells
  const ended = new Promise<string>((resolve) => {
    child.once('error', (error) => resolve(error.message));
    child.once('close', () => resolve(said.split('\n', 1)[0] || 'Carrier ended before its page was ready.'));
  });
  const stop = async () => {
    child.stdin.end();
    const late = setTimeout(() => child.kill('SIGKILL'), STOP_MS);
    await ended;
    clearTimeout(late);
  };
  child.stdin.write(`${JSON.stringify({ token } satisfies AttachedStart)}\n`);

  let timer: NodeJS.Timeout | undefined;
  const first = await Promise.race([
    new Promise<AttachedReady | string>((resolve) => createInterface({ input: child.stdout }).once('line', (line) => resolve(readyOf(line) ?? 'Carrier answered something that is not its page.'))),
    ended,
    new Promise<string>((resolve) => (timer = setTimeout(resolve, START_MS, `Carrier did not answer within ${START_MS / 1000} seconds.`))),
  ]);
  clearTimeout(timer);
  if (typeof first === 'string') {
    await stop();
    throw new Error(first);
  }
  return { url: `http://127.0.0.1:${first.port}/#code=${first.code}`, ended, stop };
}
