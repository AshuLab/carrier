import { PassThrough } from 'node:stream';
import { once } from 'node:events';
import { expect, test } from 'vitest';
import type { WebAccess } from './access.ts';
import { serveAttached } from './attached.ts';

const token = 'a'.repeat(64);

function run() {
  const [input, output] = [new PassThrough(), new PassThrough()];
  const seen: { access?: WebAccess; closed: boolean } = { closed: false };
  const done = serveAttached(input, output, async (access) => ((seen.access = access), { port: 5000, close: () => void (seen.closed = true) }));
  return { input, output, seen, done };
}

test('it serves with the token of the app, says where, and ends with the app', async () => {
  const { input, output, seen, done } = run();
  input.write(`${JSON.stringify({ token })}\n`);
  const [said] = (await once(output, 'data')) as [Buffer];
  const { port, code } = JSON.parse(String(said)) as { port: number; code: string };
  expect(port).toBe(5000);
  expect(seen.access!.redeem(code)).toBe(token);
  expect(seen.closed).toBe(false);
  input.end();
  expect(await done).toBe(true);
  expect(seen.closed).toBe(true);
});

test.each(['', 'hello', '{}', 'null', JSON.stringify({ token: 'short' })])('with no token (%j) it serves nothing', async (line) => {
  const { input, seen, done } = run();
  input.end(line && `${line}\n`);
  expect(await done).toBe(false);
  expect(seen.access).toBeUndefined();
});
