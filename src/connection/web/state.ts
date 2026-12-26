import { readFileSync, rmSync } from 'node:fs';
import { writePrivate } from '../../config/private-file.ts';

const ASK_MS = 2000;

/** What a running `carrier web` leaves in `<folder>/web/web.json`, user-only, so another one opens a tab of it instead of starting a second. */
export type WebState = { port: number; key: string };

export const writeWebState = (path: string, state: WebState) => writePrivate(path, `${JSON.stringify(state)}\n`);

export function readWebState(path: string): WebState | undefined {
  try {
    const { port, key } = JSON.parse(readFileSync(path, 'utf8')) as Partial<WebState>;
    return Number.isInteger(port) && typeof key === 'string' && /^[0-9a-f]{64}$/.test(key) ? { port: port!, key } : undefined;
  } catch {
    return undefined;
  }
}

/** Only the run that wrote it takes it away. */
export function removeWebState(path: string, key: string) {
  if (readWebState(path)?.key === key) rmSync(path, { force: true });
}

/** A code from the `carrier web` that is running; undefined when none answers (a file left by one that died counts for nothing). */
export async function askRunning(path: string): Promise<{ port: number; code: string } | undefined> {
  const state = readWebState(path);
  if (state === undefined) return undefined;
  try {
    const reply = await fetch(`http://127.0.0.1:${state.port}/code`, { method: 'POST', headers: { Authorization: `Bearer ${state.key}` }, redirect: 'error', signal: AbortSignal.timeout(ASK_MS) });
    const { code } = (await reply.json()) as { code?: unknown };
    return reply.ok && typeof code === 'string' && /^[0-9a-f]{64}$/.test(code) ? { port: state.port, code } : undefined;
  } catch {
    return undefined;
  }
}
