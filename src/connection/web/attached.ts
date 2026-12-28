import type { Readable, Writable } from 'node:stream';
import { createInterface } from 'node:readline';
import { webAccess, type WebAccess } from './access.ts';

/**
 * `carrier web --attached`: the web connection as a part of the desktop app that started it, one line of JSON each way over its pipes.
 * The app says its token first, which outlives a run: a page reconnects by itself to the run that replaces one that died.
 * The input is held open while the app lives, so the end of it, however the app ended, is the end of this.
 */
export type AttachedStart = { token: string };
export type AttachedReady = { port: number; code: string };

const tokenOf = (line: string): string | undefined => {
  try {
    const { token } = JSON.parse(line) as Partial<AttachedStart>;
    return typeof token === 'string' && /^[0-9a-f]{64}$/.test(token) ? token : undefined;
  } catch {
    return undefined;
  }
};

/** Serves with the app's token and resolves when the app goes; false when what came first was no token. */
export async function serveAttached(input: Readable, output: Writable, serve: (access: WebAccess) => Promise<{ port: number; close: () => void }>): Promise<boolean> {
  const lines = createInterface({ input });
  const gone = new Promise<void>((resolve) => lines.once('close', resolve));
  const first = await Promise.race([new Promise<string>((resolve) => lines.once('line', resolve)), gone.then(() => '')]);
  const token = tokenOf(first);
  if (token === undefined) {
    lines.close();
    return false;
  }
  const access = webAccess(Date.now, token);
  const web = await serve(access);
  output.write(`${JSON.stringify({ port: web.port, code: access.newCode() } satisfies AttachedReady)}\n`);
  await gone;
  web.close();
  return true;
}
