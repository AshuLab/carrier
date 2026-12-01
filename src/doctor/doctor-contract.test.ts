import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { expect, test } from 'vitest';
import { loadWithProviders } from '../config/testing.ts';
import { FakeSkills } from '../harnesses/fake-skills.ts';
import { runDoctor, type DoctorDeps } from './doctor.ts';

// The contract with the macOS app: its tests and the app run on fixtures read these files (macos/Tests/CarrierCoreTests/DoctorChecksTests.swift, `doctorFixtureOutput`).
// The checks are what `carrier doctor --json` prints for a setup with three repos: one in order, one whose reviewer cannot sign and whose Solve labels are missing, one the identity cannot read.
// UPDATE_FIXTURES=1 rewrites them.
const loaded = loadWithProviders({
  repos: [{ name: 'acme/web' }, { name: 'acme/api' }, { name: 'acme/a-really-long-repository-name-for-the-sidebar' }],
  profiles: { 'acme-author': { kind: 'forge', agent: 'acme-author' }, 'acme-reviewer': { kind: 'forge', agent: 'acme-reviewer' }, 'acme-lead': { kind: 'forge', agent: 'acme-lead' }, 'acme-gh': { kind: 'gh' } },
  orchestratorProfile: 'acme-gh',
  providers: { claude: { harness: 'claude' }, codex: { harness: 'codex' } },
  // the skills the app's own fixture config names (`fixtureConfig`), so the Roles screens have an answer for each
  skills: { fix: 'my-fix', lead: { review: 'lead-review', publish: null } },
  agents: {
    author: { profile: 'acme-author', provider: 'claude', model: 'm' },
    reviewer: { profile: 'acme-reviewer', provider: 'codex', model: 'm', skills: { review: { review: 'my-review' } } },
    extraReviewers: { usabilidad: { type: 'ux', name: 'Usabilidad', profile: 'acme-gh', provider: 'codex', model: 'm', skills: { review: { review: 'ux-review', publish: null } } } },
    leadReviewer: { profile: 'acme-lead', provider: 'claude', model: 'm' },
  },
});
if (loaded.ok === false) throw new Error(JSON.stringify(loaded.errors));

// what each skill the file names finds: a named one that is absent fails, one that cannot be read warns, and Solve's `code-post` absent is a note (a warning that says the epic runs anyway)
const skills = new FakeSkills();
skills.answers = { 'my-fix': 'absent', 'my-review': 'cannot-tell', 'code-post': 'absent' };

const long = 'acme/a-really-long-repository-name-for-the-sidebar';
const deps: DoctorDeps = {
  which: () => true,
  mint: async (profile, repo) => {
    if (repo === 'acme/api' && profile.kind === 'forge' && profile.agent === 'acme-reviewer') throw new Error('acme-reviewer has no installations on acme/api');
    return 'token';
  },
  listLabels: async (_config, repo) => {
    if (repo === long) throw new Error('Not Found');
    return repo === 'acme/api' ? ['bug'] : ['solve:epic', 'solve:epic:ready'];
  },
  localModels: async () => [],
  loggedIn: async () => true,
  commandRuns: async () => true,
  startAgy: () => {
    throw new Error('no agy here');
  },
  skills,
  projects: () => ({ ok: true, has: (repo) => repo !== 'acme/api', clone: (repo) => `/projects/${repo}` }),
};

test('the doctor checks equal doctor.json, with a code and params beside each detail and each fix', async () => {
  // a folder too long for the control socket: the one warning, with a detail and a fix
  const checks = await runDoctor(loaded.config, `/Users/dev/${'carrier-'.repeat(9)}`, deps);
  const json = `${JSON.stringify(checks, null, 2)}\n`;
  for (const folder of ['Tests/Fixtures', 'DevFixtures']) {
    const file = fileURLToPath(new URL(`../../macos/${folder}/doctor.json`, import.meta.url));
    if (process.env.UPDATE_FIXTURES === '1') writeFileSync(file, json);
    expect(json).toBe(readFileSync(file, 'utf8'));
  }
  // every check that has words for a detail or a fix has its code, and the other way round
  for (const check of checks) {
    expect(check.detail !== undefined).toBe(check.detailCode !== undefined && check.detailParams !== undefined);
    expect(check.fix !== undefined).toBe(check.fixCode !== undefined && check.fixParams !== undefined);
  }
  expect(checks.map((check) => check.status)).toEqual(expect.arrayContaining(['ok', 'warn', 'fail']));
  expect(checks.some((check) => check.detail !== undefined && check.fix === undefined)).toBe(true);
  // the check of a skill carries the repo, the role and the skill beside its sentence, and no other check carries a role or a skill
  const skillChecks = checks.filter((check) => / can use the skill /.test(check.name));
  expect(skillChecks.length).toBeGreaterThan(0);
  for (const check of skillChecks) {
    expect(check.repo).toEqual(expect.any(String));
    expect(check.role).toEqual(expect.any(String));
    expect(check.skill).toEqual(expect.any(String));
    expect(check.name).toBe(`${check.repo} ${check.role} can use the skill ${check.skill}`);
  }
  expect(skillChecks.map((check) => check.role)).toEqual(expect.arrayContaining(['author', 'reviewer', 'lead']));
  expect(checks.filter((check) => skillChecks.includes(check) === false).every((check) => check.role === undefined && check.skill === undefined)).toBe(true);
});
