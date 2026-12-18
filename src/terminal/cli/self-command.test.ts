import { afterEach, expect, test } from 'vitest';
import { selfCommand } from './self-command.ts';

const original = process.argv;
afterEach(() => {
  process.argv = original;
});

test('under Node it runs the script again with the flags Node was given', () => {
  process.argv = ['node', '/app/dist/terminal/cli/main.js', 'start'];
  expect(selfCommand(['--config', 'a.json'])).toEqual([process.execPath, ...process.execArgv, '/app/dist/terminal/cli/main.js', '--config', 'a.json']);
});

test('a compiled executable runs itself, with no script of its own to hand over', () => {
  process.argv = ['bun', '/$bunfs/root/main.ts', 'start'];
  expect(selfCommand(['server', '--listen', 'tailscale'])).toEqual([process.execPath, 'server', '--listen', 'tailscale']);
});

test('no script at all (a bare REPL) is the executable alone', () => {
  process.argv = ['node'];
  expect(selfCommand(['status'])).toEqual([process.execPath, 'status']);
});
