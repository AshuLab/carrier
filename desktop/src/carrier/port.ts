import { readFileSync } from 'node:fs';
import { createServer } from 'node:net';
import { writePrivate } from '../../../src/config/private-file.ts';

const FIRST = 47781;
const LAST = 47799;

const isFree = (port: number) =>
  new Promise<boolean>((resolve) => {
    const server = createServer();
    server.once('error', () => resolve(false));
    server.listen(port, '127.0.0.1', () => server.close(() => resolve(true)));
  });

function savedPort(path: string): number | undefined {
  try {
    const port = Number(readFileSync(path, 'utf8'));
    return Number.isInteger(port) && port >= FIRST && port <= LAST ? port : undefined;
  } catch {
    return undefined;
  }
}

/** The port of the page, always the same once chosen: the browser keeps what the person set by address, port included, so another port would look like a new installation. */
export async function portOf(path: string): Promise<number> {
  const saved = savedPort(path);
  if (saved !== undefined) return saved;
  for (let port = FIRST; port <= LAST; port += 1) {
    if (await isFree(port)) {
      writePrivate(path, `${port}\n`);
      return port;
    }
  }
  throw new Error(`Every port from ${FIRST} to ${LAST} is taken by other programs.`);
}
