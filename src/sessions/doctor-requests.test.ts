import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { engineConfigPathOf } from '../config/places.ts';
import { addProjects, validEngineFile, validEngineRepos } from '../config/testing.ts';
import type { DoctorDeps } from '../doctor/doctor.ts';
import { FakeSkills } from '../harnesses/fake-skills.ts';
import { doctorRequests } from './doctor-requests.ts';
import { sessionsRequest } from './server.ts';

// `listDoctorChecks` over a real Carrier folder with fake probes: no process is run and no token is minted. Its reply is the golden chat-doctor-checks.json (UPDATE_FIXTURES=1 rewrites it).
let folder: string;
beforeEach(() => {
  folder = mkdtempSync(join(tmpdir(), 'dr-'));
});
afterEach(() => rmSync(folder, { recursive: true, force: true }));
const seed = (file: object = validEngineFile) => {
  writeFileSync(engineConfigPathOf(folder), JSON.stringify(file));
  addProjects(folder, validEngineRepos);
};
const deps = (over: Partial<DoctorDeps> = {}): Partial<DoctorDeps> => ({
  which: () => true,
  mint: async () => 'secret-token',
  listLabels: async () => ['solve:epic', 'solve:epic:ready'],
  localModels: async () => [],
  loggedIn: async (harness) => harness === 'claude',
  commandRuns: async () => true,
  startAgy: () => {
    throw new Error('no agy here');
  },
  skills: new FakeSkills(),
  ...over,
});

test('a host with no engine.json refuses in words: Carrier is not set up there', async () => {
  await expect(doctorRequests(folder, deps()).listDoctorChecks()).rejects.toMatchObject({ code: 'doctor.notSetUp' });
});

test('a config the engine would not load refuses with the key of its first problem and runs nothing', async () => {
  let asked = 0;
  seed({ ...validEngineFile, finishedWindowDays: 99 });
  const { listDoctorChecks } = doctorRequests(folder, deps({ which: () => (asked++, true) }));
  await expect(listDoctorChecks()).rejects.toMatchObject({ code: 'doctor.configInvalid', params: { path: 'finishedWindowDays' } });
  writeFileSync(engineConfigPathOf(folder), '{ nope');
  await expect(listDoctorChecks()).rejects.toMatchObject({ code: 'doctor.configInvalid', params: { path: '(file)' } });
  expect(asked).toBe(0);
});

test('the checks are what carrier doctor --json prints, a watched repo that is no project reported by its own check and not a refusal, and the request and reply equal chat-doctor-checks.json', async () => {
  seed({ ...validEngineFile, repos: [...validEngineFile.repos, { name: 'new/one' }] });
  const request = { cmd: 'doctorChecks'.replace('doctorChecks', 'listDoctorChecks') };
  expect(sessionsRequest.safeParse({ id: 1, ...request }).success).toBe(true);
  expect(sessionsRequest.safeParse({ id: 1, ...request, extra: 1 }).success).toBe(false);
  const reply = { ok: true, data: await doctorRequests(folder, deps()).listDoctorChecks() };
  const checks = (reply.data as { checks: { name: string; status: string; fix?: string; detailCode?: string }[] }).checks;
  expect(checks).toContainEqual(expect.objectContaining({ name: 'new/one is a project', status: 'fail', detailCode: 'doctor.notAProject' }));
  expect(checks).toContainEqual(expect.objectContaining({ name: 'codex provider codex is logged in', status: 'fail', fix: expect.any(String) }));
  expect(JSON.stringify(reply)).not.toContain('secret-token');
  const json = `${JSON.stringify({ request, reply }, null, 2)}\n`;
  const file = fileURLToPath(new URL('../../macos/Tests/Fixtures/chat-doctor-checks.json', import.meta.url));
  if (process.env.UPDATE_FIXTURES === '1') writeFileSync(file, json);
  expect(json).toBe(readFileSync(file, 'utf8'));
});

test('a run that does not end in the limit is refused with the seconds, stops before its next check, and the next request runs again', async () => {
  seed();
  const reached: string[] = [];
  const slow = deps({ loggedIn: () => new Promise<boolean>((resolve) => setTimeout(() => resolve(true), 120)), mint: async (_profile, repo) => (reached.push(repo), 'token') });
  const { listDoctorChecks } = doctorRequests(folder, slow, 50);
  await expect(listDoctorChecks()).rejects.toMatchObject({ code: 'doctor.timedOut', params: { seconds: 0.05 } });
  await new Promise((resolve) => setTimeout(resolve, 200));
  expect(reached).toEqual([]); // the login answered after the limit, and the run stopped there instead of going on to GitHub
  expect(((await doctorRequests(folder, deps()).listDoctorChecks()) as { checks: unknown[] }).checks.length).toBeGreaterThan(0);
});

test('two requests at once share one run, so the checks that ask GitHub are not run twice', async () => {
  seed();
  let listed = 0;
  const { listDoctorChecks } = doctorRequests(folder, deps({ listLabels: async () => (listed++, ['solve:epic', 'solve:epic:ready']) }));
  const [a, b] = await Promise.all([listDoctorChecks(), listDoctorChecks()]);
  expect(a).toBe(b);
  expect(listed).toBe(validEngineRepos.length);
  await listDoctorChecks();
  expect(listed).toBe(validEngineRepos.length * 2);
});
