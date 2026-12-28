import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { attempts } from '../attempts.ts';
import { keepCarrier } from './keep.ts';
import { portOf } from './port.ts';
import { runCarrier, type Run } from './run.ts';

let dir: string;
beforeEach(() => void (dir = mkdtempSync(join(tmpdir(), 'desktop-'))));
afterEach(() => rmSync(dir, { recursive: true, force: true }));

const token = 'a'.repeat(64);
const code = 'b'.repeat(64);
/** A program that plays `carrier web --attached`. */
const played = (script: string) => ({ command: process.execPath, args: ['-e', script, '--'] });

test('it gives the page of the Carrier it started, which ends with its input', async () => {
  const run = await runCarrier(played(`process.stdin.once('data', (line) => console.log(JSON.stringify({ port: 5000, code: JSON.parse(line).token === '${token}' ? '${code}' : '' }))).resume()`), 5000, token);
  expect(run.url).toBe(`http://127.0.0.1:5000/#code=${code}`);
  await run.stop();
});

test.each([
  ['it says why it could not start', `process.stderr.write('port 5000 is taken by another program.\\nmore'); process.exit(1)`, 'port 5000 is taken by another program.'],
  ['it ends in silence', 'process.exit(1)', 'Carrier ended before its page was ready.'],
  ['it says something else', `console.log('hello'); process.stdin.resume()`, 'Carrier answered something that is not its page.'],
])('%s', async (_name, script, message) => {
  await expect(runCarrier(played(script), 5000, token)).rejects.toThrow(message);
});

test('a program that is not there is an error and not a crash', async () => {
  await expect(runCarrier({ command: join(dir, 'nothing'), args: [] }, 5000, token)).rejects.toThrow('ENOENT');
});

function fakeRuns() {
  const ends: (() => void)[] = [];
  const start = vi.fn(async (): Promise<Run> => {
    const { promise, resolve } = Promise.withResolvers<void>();
    ends.push(resolve);
    return { url: '', ended: promise, stop: async () => resolve() };
  });
  return { ends, start };
}

test('one that ends by itself is started again, until it ends too often', async () => {
  const { ends, start } = fakeRuns();
  const failed = vi.fn();
  const carrier = keepCarrier(start, failed, attempts(2));
  await carrier.start();
  await carrier.start();
  expect(start).toHaveBeenCalledTimes(1);
  ends[0]!();
  await vi.waitFor(() => expect(ends).toHaveLength(2));
  ends[1]!();
  await vi.waitFor(() => expect(ends).toHaveLength(3));
  ends[2]!();
  await vi.waitFor(() => expect(failed).toHaveBeenCalledOnce());
  await carrier.start(); // the person tries again
  expect(ends).toHaveLength(4);
});

test('one that is stopped is not started again', async () => {
  const { start } = fakeRuns();
  const carrier = keepCarrier(start, vi.fn());
  await carrier.start();
  await carrier.stop();
  await new Promise((resolve) => setTimeout(resolve, 20));
  expect(start).toHaveBeenCalledOnce();
});

test('attempts are given back with time', () => {
  let now = 0;
  const may = attempts(1, 100, () => now);
  expect([may(), may()]).toEqual([true, false]);
  now = 100;
  expect(may()).toBe(true);
});

test('the port is chosen once, over one that is taken, and kept', async () => {
  const path = join(dir, 'desktop', 'port');
  const first = await portOf(path);
  expect(Number(readFileSync(path, 'utf8'))).toBe(first);
  const other = createServer();
  await new Promise<void>((resolve) => other.listen(first, '127.0.0.1', resolve));
  try {
    expect(await portOf(path)).toBe(first); // another address would lose what the person set: whoever starts says it is taken
    expect(await portOf(join(dir, 'other'))).not.toBe(first);
  } finally {
    other.close();
  }
  writeFileSync(path, 'nonsense');
  expect(await portOf(path)).toBeGreaterThan(0);
});
