import { spawnSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { connect } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterAll, beforeAll, expect, test, vi } from 'vitest';

// A real sessions service in a detached process of its own Carrier folder (ADR 0081): it says when its projects change, once, and it says nothing while nothing changes; the revision it gives is a digest of content, so it is the same
// after the service restarts and a hand edit of projects.json is found by the next read (the client's safety read).
const main = join(import.meta.dirname, '..', 'terminal', 'cli', 'main.ts');
let folder: string;
const closers: (() => void)[] = [];

const carrier = (...args: string[]) => spawnSync(process.execPath, [main, ...args], { encoding: 'utf8', env: { ...process.env, CARRIER_HOME: folder } });
const socketPath = () => join(folder, 'sessions', 'state', 'sessions.sock');
const projectsFile = () => join(folder, 'projects.json');
const entries = () => (JSON.parse(readFileSync(projectsFile(), 'utf8')) as { projects: { path: string }[] }).projects.map((entry) => entry.path);

/** A raw line client of the host's socket: every line it is sent, in order, notices and replies alike. */
async function lines() {
  const socket = connect(socketPath());
  socket.setEncoding('utf8');
  const got: any[] = [];
  let buffer = '';
  socket.on('data', (chunk: string) => {
    buffer += chunk;
    for (let at = buffer.indexOf('\n'); at >= 0; at = buffer.indexOf('\n')) {
      got.push(JSON.parse(buffer.slice(0, at)));
      buffer = buffer.slice(at + 1);
    }
  });
  closers.push(() => void socket.destroy());
  await vi.waitFor(() => expect(got[0]).toMatchObject({ event: 'hello' }), { timeout: 10_000 });
  let next = 1;
  const ask = async (cmd: string, fields: object = {}) => {
    const id = next++;
    socket.write(`${JSON.stringify({ id, cmd, ...fields })}\n`);
    await vi.waitFor(() => expect(got.some((line) => line.id === id)).toBe(true));
    return got.find((line) => line.id === id);
  };
  return { got, ask, hello: got[0], close: () => socket.destroy(), notices: () => got.filter((line) => line.topic === 'projects') };
}

const quiet = (ms = 400) => new Promise((resolve) => setTimeout(resolve, ms));

beforeAll(() => {
  // a short folder: a socket path holds 103 bytes on macOS
  folder = mkdtempSync(join(tmpdir(), 'pj-'));
  expect(carrier('chat', '--list').status).toBe(0);
});

afterAll(() => {
  closers.forEach((close) => close());
  carrier('chat', '--stop');
  rmSync(folder, { recursive: true, force: true });
});

test('a subscribed client hears of each change of the projects once and of nothing while it is idle, the revision survives a restart, and a hand edit is found by the next read', async () => {
  const app = join(folder, 'work', 'app');
  const lib = join(folder, 'work', 'lib');
  mkdirSync(app, { recursive: true });
  mkdirSync(lib, { recursive: true });
  const a = await lines();
  expect(a.hello.capabilities).toEqual(expect.arrayContaining(['liveUpdates', 'listProjects', 'projectsNotices']));
  const first = (await a.ask('listProjects')).data;
  expect(first).toMatchObject({ projects: [], rev: expect.stringMatching(/^[0-9a-f]{16}$/) });
  // the reply of subscribe is the revision the client holds
  expect((await a.ask('subscribe', { projects: true })).data).toMatchObject({ projectsRev: first.rev });
  await quiet();
  expect(a.notices()).toEqual([]); // idle: nothing is said

  // one change, one notice, and the revision of the notice is the one the next read gives
  await a.ask('addProject', { folder: app });
  await vi.waitFor(() => expect(a.notices()).toHaveLength(1));
  const second = (await a.ask('listProjects')).data;
  expect(a.notices()[0]).toEqual({ event: 'changed', topic: 'projects', rev: second.rev });
  expect(second.rev).not.toBe(first.rev);
  // a change that alters nothing the app reads (the folder is a project already) says nothing
  expect((await a.ask('addProject', { folder: app })).data).toMatchObject({ added: false });
  await quiet();
  expect(a.notices()).toHaveLength(1);

  // a project the service makes by itself is told as the person's change is
  const made = await a.ask('newProject', { name: 'made' });
  expect(made.ok).toBe(true);
  await vi.waitFor(() => expect(a.notices()).toHaveLength(2));
  const third = (await a.ask('listProjects')).data;
  expect(a.notices()[1]).toEqual({ event: 'changed', topic: 'projects', rev: third.rev });
  await a.ask('updateProject', { path: app, pinned: true });
  await vi.waitFor(() => expect(a.notices()).toHaveLength(3));
  await a.ask('removeProject', { path: app });
  await vi.waitFor(() => expect(a.notices()).toHaveLength(4));
  await quiet();
  expect(a.notices()).toHaveLength(4);

  // a client that did not name the topic is told none of it
  const old = await lines();
  await old.ask('subscribe', { sessions: true });
  await a.ask('addProject', { folder: lib });
  await vi.waitFor(() => expect(a.notices()).toHaveLength(5));
  expect(old.notices()).toEqual([]);

  // the revision is a digest of content: a restart of the service with the same file gives the same one
  const before = (await a.ask('listProjects')).data.rev;
  a.close();
  old.close();
  expect(carrier('chat', '--stop').status).toBe(0);
  await vi.waitFor(() => expect(carrier('chat', '--list').status).toBe(0), { timeout: 15_000 });
  const b = await lines();
  expect((await b.ask('listProjects')).data.rev).toBe(before);
  expect((await b.ask('subscribe', { projects: true })).data.projectsRev).toBe(before);

  // a hand edit says nothing, and the next read (the client's safety read) gives another revision
  writeFileSync(projectsFile(), JSON.stringify({ projects: [...entries().map((path) => ({ path, origin: 'added' })), { path: app, origin: 'added' }] }));
  await quiet();
  expect(b.notices()).toEqual([]);
  const edited = (await b.ask('listProjects')).data;
  expect(edited.rev).not.toBe(before);
  expect(edited.projects.map((project: any) => project.path)).toContain(app);
  // and a change through the service afterwards is told against the file as it is now
  await b.ask('removeProject', { path: app });
  await vi.waitFor(() => expect(b.notices()).toHaveLength(1));
  expect(b.notices()[0].rev).not.toBe(edited.rev);
}, 90_000);
