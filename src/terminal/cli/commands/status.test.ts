import { mkdirSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { createServer, type Server } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { startControlServer } from '../../../control/server.ts';
import type { SessionsReply } from '../../../control/replies.ts';
import type { PanelEpic, PanelSnapshot } from '../../../status/types.ts';
import { ControlRefused } from '../control-client.ts';
import { stagesOf, statusCommand, unknownEpic } from './status.ts';

let root: string;
let closers: (() => void)[];
beforeEach(() => {
  root = mkdtempSync(join(tmpdir(), 'st-')); // short: a socket path holds 103 bytes on macOS
  mkdirSync(join(root, 'engine', 'state'), { recursive: true });
  closers = [];
});
afterEach(() => {
  for (const close of closers) close();
  rmSync(root, { recursive: true, force: true });
  vi.restoreAllMocks();
});

const epic = (issue: number): PanelEpic => ({
  repo: 'A/a', issue, status: 'running', stage: 'review', round: 1, maxReviews: 5, blockers: 0, stageSince: 0, lastActivityAt: null,
  issueUrl: `https://github.com/A/a/issues/${issue}`, prUrl: null, lastError: null, needsHumanReason: null, slices: null, executionId: null,
});
const snapshot: PanelSnapshot = { now: 2_000_000, slots: { busy: 2, total: 3 }, queue: [], epics: [epic(1), epic(2)], startedAt: 0, repos: 1, nextCheckAt: null, problem: null, paused: false, done: [] };
const stages = (took: number): SessionsReply => ({
  sessions: [{ executionId: 'e', stage: 'ship', role: 'author', round: null, agent: {} as never, profile: null, status: 'finished', startedAt: 0, finishedAt: took * 60_000, resume: null, result: { outcome: 'completed', summary: 's', verification: null, reason: null }, failure: null }],
});

async function printed() {
  const written: string[] = [];
  vi.spyOn(process.stdout, 'write').mockImplementation((text) => (written.push(String(text)), true));
  const code = await statusCommand(root);
  return { code, text: written.join('') };
}

test('status prints the stage lines of a running epic taken over the socket', async () => {
  const asked: string[] = [];
  const controls = {
    poll: () => {}, setPaused: () => {}, logs: () => [],
    sessions: (repo: string, issue: number) => (asked.push(`${repo}#${issue}`), stages(14)),
    events: () => null, epic: () => null, files: () => null, fileDiff: () => null, availableRepos: () => Promise.resolve({ repos: [], hasMore: false }), resumeEpic: () => Promise.resolve(), recoverEpic: () => Promise.resolve(), dismissEpic: () => {}, reload: () => {}, setWatchedRepos: () => ({ saved: {}, engine: 'applied' as const }), editBehavior: () => ({ saved: {}, engine: 'applied' as const }), editEngineFile: () => ({ saved: {}, engine: 'applied' as const }), createSkill: () => { throw new Error('not used'); }, listSkills: () => Promise.reject(new Error('not used')),
  };
  closers.push((await startControlServer({ stateDir: join(root, 'engine', 'state'), snapshot: () => snapshot, startedAt: 1, controls, stop: async () => {} })).close);
  const { code, text } = await printed();
  expect(code).toBe(0);
  expect(text).toContain('ship ✓ 14m 00s');
  expect(asked).toEqual(['A/a#1', 'A/a#2']);
});

test('status draws the kind of a failed stage in the history, and a failed stage with no kind as before', async () => {
  const failed = { ...stages(4).sessions[0]!, status: 'failed' as const, result: null };
  const killed = { ...failed, failure: { kind: 'killed' as const, detail: 'SIGKILL', exitCode: null, signal: 'SIGKILL', hostFreeMemMb: null, hostLoad: null } };
  const controls = {
    poll: () => {}, setPaused: () => {}, logs: () => [],
    sessions: (_repo: string, issue: number) => ({ sessions: [issue === 1 ? killed : failed] }),
    events: () => null, epic: () => null, files: () => null, fileDiff: () => null, availableRepos: () => Promise.resolve({ repos: [], hasMore: false }), resumeEpic: () => Promise.resolve(), recoverEpic: () => Promise.resolve(), dismissEpic: () => {}, reload: () => {}, setWatchedRepos: () => ({ saved: {}, engine: 'applied' as const }), editBehavior: () => ({ saved: {}, engine: 'applied' as const }), editEngineFile: () => ({ saved: {}, engine: 'applied' as const }), createSkill: () => { throw new Error('not used'); }, listSkills: () => Promise.reject(new Error('not used')),
  };
  closers.push((await startControlServer({ stateDir: join(root, 'engine', 'state'), snapshot: () => snapshot, startedAt: 1, controls, stop: async () => {} })).close);
  const { text } = await printed();
  expect(text).toContain('ship ✗ killed 4m 00s');
  expect(text.match(/ship 4m 00s/g)).toHaveLength(1);
});

test('a sessions request that errors or answers unknown epic leaves that epic without detail and the others keep theirs; exit stays 0', async () => {
  const controls = {
    poll: () => {}, setPaused: () => {}, logs: () => [],
    sessions: (_repo: string, issue: number) => {
      if (issue === 1) return null; // unknown epic
      return stages(7);
    },
    events: () => null, epic: () => null, files: () => null, fileDiff: () => null, availableRepos: () => Promise.resolve({ repos: [], hasMore: false }), resumeEpic: () => Promise.resolve(), recoverEpic: () => Promise.resolve(), dismissEpic: () => {}, reload: () => {}, setWatchedRepos: () => ({ saved: {}, engine: 'applied' as const }), editBehavior: () => ({ saved: {}, engine: 'applied' as const }), editEngineFile: () => ({ saved: {}, engine: 'applied' as const }), createSkill: () => { throw new Error('not used'); }, listSkills: () => Promise.reject(new Error('not used')),
  };
  closers.push((await startControlServer({ stateDir: join(root, 'engine', 'state'), snapshot: () => snapshot, startedAt: 1, controls, stop: async () => {} })).close);
  const { code, text } = await printed();
  expect(code).toBe(0);
  expect(text.match(/ship ✓/g)).toHaveLength(1);

  controls.sessions = () => {
    throw new Error('boom'); // answered as an internal error
  };
  const failing = await printed();
  expect([failing.code, failing.text]).toEqual([0, expect.stringContaining('A/a #1')]);
  expect(failing.text).not.toContain('ship ✓');
});

test('against an engine whose hello does not list sessions, no sessions request is sent and the snapshot is drawn alone', async () => {
  const requests: string[] = [];
  const server: Server = createServer((socket) => {
    socket.setEncoding('utf8');
    socket.write(`${JSON.stringify({ event: 'hello', protocol: 1, pid: 1, startedAt: 1, version: '0.0.1', capabilities: [] })}\n`);
    socket.on('data', (chunk: string) => {
      for (const line of chunk.split('\n').filter(Boolean)) {
        const { id, cmd } = JSON.parse(line);
        requests.push(cmd);
        socket.write(`${JSON.stringify(cmd === 'snapshot' ? { id, ok: true, data: snapshot } : { id, ok: false, error: 'unknown command' })}\n`);
      }
    });
  });
  await new Promise<void>((resolve) => server.listen(join(root, 'engine', 'state', 'control.sock'), resolve));
  closers.push(() => server.close());
  const { code, text } = await printed();
  expect(code).toBe(0);
  expect(text).toContain('A/a #1');
  expect(requests).toEqual(['snapshot']);
});

test('status asks for the stages of the epics that need a person and the ones ready for test too', async () => {
  const asked: string[] = [];
  const controls = {
    poll: () => {}, setPaused: () => {}, logs: () => [],
    sessions: (repo: string, issue: number) => (asked.push(`${repo}#${issue}`), stages(14)),
    events: () => null, epic: () => null, files: () => null, fileDiff: () => null, availableRepos: () => Promise.resolve({ repos: [], hasMore: false }), resumeEpic: () => Promise.resolve(), recoverEpic: () => Promise.resolve(), dismissEpic: () => {}, reload: () => {}, setWatchedRepos: () => ({ saved: {}, engine: 'applied' as const }), editBehavior: () => ({ saved: {}, engine: 'applied' as const }), editEngineFile: () => ({ saved: {}, engine: 'applied' as const }), createSkill: () => { throw new Error('not used'); }, listSkills: () => Promise.reject(new Error('not used')),
  };
  const more: PanelSnapshot = {
    ...snapshot,
    epics: [{ ...epic(1), status: 'needs_human', needsHumanReason: 'stuck' }],
    done: [{ repo: 'A/a', issue: 3, title: null, labels: [], prNumber: 9, finishedAt: 1_000_000, executionId: 'e' }],
  };
  closers.push((await startControlServer({ stateDir: join(root, 'engine', 'state'), snapshot: () => more, startedAt: 1, controls, stop: async () => {} })).close);
  const { code, text } = await printed();
  expect(code).toBe(0);
  expect(asked).toEqual(['A/a#1', 'A/a#3']);
  expect(text.match(/ship ✓ 14m 00s/g)).toHaveLength(2);
});

// A client whose `sessions` request is refused as the engine would, in words that are not today's.
const refusing = (error: Error) => ({ hello: { capabilities: ['sessions'] } as never, request: () => Promise.reject(error) });

test('an epic is left without detail by the code epic.unknown, whatever the words', async () => {
  expect(await stagesOf(refusing(new ControlRefused('there is no such epic', 'epic.unknown')), 'A/a', 1)).toBeNull();
});

test('a refusal with another code, or none, is a failure to ask again, whatever its words', async () => {
  expect(await stagesOf(refusing(new ControlRefused('unknown epic', 'request.internal')), 'A/a', 1)).toBeUndefined();
  expect(await stagesOf(refusing(new ControlRefused('unknown epic')), 'A/a', 1)).toBeUndefined();
});

test('the code status decides by is in the golden list of text codes', () => {
  const codes = Object.keys(JSON.parse(readFileSync(fileURLToPath(new URL('../../../../macos/Tests/Fixtures/text-codes.json', import.meta.url)), 'utf8')));
  expect(codes).toContain(unknownEpic);
});
