import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { engineConfigPathOf } from '../config/places.ts';
import { addProjects, validEngineFile, validEngineRepos } from '../config/testing.ts';
import { engineConfigRev } from './engine-config-rev.ts';
import { engineRequests, type EngineSetupHost } from './engine-requests.ts';
import { fakeEngine } from './fake-engine.ts';
import { sessionsRequest } from './server.ts';
import { skillRequests } from './skill-requests.ts';

// The contract with the macOS app for the requests that write `engine.json` (ADR 0067): each file holds the request as the app builds it (its tests encode theirs and compare)
// and the reply the sessions service gives it with an engine that applies the file. UPDATE_FIXTURES=1 rewrites them; the request must be one the sessions socket accepts.
// the bots a role may sign as: the engine reads the Agent Forge registry itself
let registry: string;
beforeEach(() => {
  registry = mkdtempSync(join(tmpdir(), 'cg-'));
  writeFileSync(join(registry, 'agents.json'), JSON.stringify({ agents: [{ name: 'artanis-agent', label: 'Artanis', appId: 123456, privateKeyPath: '/secret/key.pem' }, { name: 'nova', appId: 'not-a-number', clientSecret: 'shh' }] }));
  vi.stubEnv('AGENT_FORGE_CONFIG', join(registry, 'agents.json'));
});
afterEach(() => {
  vi.unstubAllEnvs();
  rmSync(registry, { recursive: true, force: true });
});

// the machine of the setup: a `gh` login, Agent Forge installed, and nothing else to start a model from
const setupHost: EngineSetupHost = { ghLogin: async () => 'diego', which: () => true, codexModel: () => undefined, codexModels: () => [{ value: 'gpt-5-codex' }], agyModels: () => [], localModels: async () => [] };

/** `file: null` is a folder with no `engine.json`, the one Fleet's setup starts from, and with no engine running either. */
async function golden(name: string, built: { cmd: string; [field: string]: unknown }, file: object | null = validEngineFile) {
  const folder = mkdtempSync(join(tmpdir(), 'cg-'));
  const engine = file === null ? { close: () => {} } : await fakeEngine(folder, 'applied');
  try {
    if (file !== null) writeFileSync(engineConfigPathOf(folder), JSON.stringify(file));
    addProjects(folder, [...validEngineRepos, 'new/one']);
    expect(sessionsRequest.safeParse({ id: 1, ...built }).success).toBe(true);
    let told = 0;
    const written = () => void told++;
    const handlers = { ...engineRequests(folder, setupHost, written), ...skillRequests(folder, undefined, undefined, written) } as unknown as Record<string, (request: unknown) => Promise<unknown>>;
    const json = `${JSON.stringify({ request: built, reply: { ok: true, data: await handlers[built.cmd]!(built) } }, null, 2)}\n`;
    // every request that writes `engine.json` tells the hub once (ADR 0097), and a read tells nothing
    expect(told, `${built.cmd} tells the hub`).toBe(['getEngineConfig', 'getEngineSetup', 'listForgeAgents', 'listWatchedRepos', 'listSkills'].includes(built.cmd) ? 0 : 1);
    const golden = fileURLToPath(new URL(`../../apple/Tests/Fixtures/${name}.json`, import.meta.url));
    if (process.env.UPDATE_FIXTURES === '1') writeFileSync(golden, json);
    expect(json).toBe(readFileSync(golden, 'utf8'));
  } finally {
    engine.close();
    rmSync(folder, { recursive: true, force: true });
  }
}

test('the setWatchedRepos request and reply equal engine-set-watched-repos.json', async () => {
  await golden('engine-set-watched-repos', { cmd: 'setWatchedRepos', repos: ['acme/web', 'AshuLab/carrier', 'new/one'] });
});

test('the watchProject and unwatchProject requests and their replies equal engine-watch-project.json and engine-unwatch-project.json', async () => {
  await golden('engine-watch-project', { cmd: 'watchProject', repo: 'new/one' });
  await golden('engine-unwatch-project', { cmd: 'unwatchProject', repo: 'ACME/web' });
});

test('the listWatchedRepos request and reply equal engine-list-watched-repos.json, with an engine that answers', async () => {
  await golden('engine-list-watched-repos', { cmd: 'listWatchedRepos' });
});

test('the getEngineConfig request and reply equal engine-get-config.json: the config as the engine loads it, with a revision', async () => {
  await golden('engine-get-config', { cmd: 'getEngineConfig' });
});

test('the listForgeAgents request and reply equal engine-list-forge-agents.json, and say nothing but the name, the label and the app id of each bot', async () => {
  await golden('engine-list-forge-agents', { cmd: 'listForgeAgents' });
  const json = readFileSync(fileURLToPath(new URL('../../apple/Tests/Fixtures/engine-list-forge-agents.json', import.meta.url)), 'utf8');
  expect(json).not.toMatch(/secret|shh|privateKey/);
});

test('the getEngineSetup request and reply equal engine-get-setup.json: the login and the bots, with no word of the registry beyond the name, the label and the app id', async () => {
  await golden('engine-get-setup', { cmd: 'getEngineSetup' }, null);
  const json = readFileSync(fileURLToPath(new URL('../../apple/Tests/Fixtures/engine-get-setup.json', import.meta.url)), 'utf8');
  expect(json).not.toMatch(/secret|shh|privateKey/);
});

test('the createEngineConfig requests, without and with a lead reviewer, and their replies equal engine-create-config.json and engine-create-config-lead.json', async () => {
  const author = { identity: { kind: 'gh' }, provider: 'claude' };
  const reviewer = { identity: { kind: 'forge', agent: 'nova' }, provider: 'codex' };
  await golden('engine-create-config', { cmd: 'createEngineConfig', author, reviewer, repos: ['acme/web'] }, null);
  await golden('engine-create-config-lead', { cmd: 'createEngineConfig', author, reviewer, leadReviewer: { identity: { kind: 'forge', agent: 'artanis-agent' }, provider: 'agy' }, repos: [] }, null);
});

test('getEngineConfig changes with the file and not with a restart: its revision is a digest of what it says', async () => {
  const folder = mkdtempSync(join(tmpdir(), 'cg-'));
  try {
    addProjects(folder, validEngineRepos);
    const { getEngineConfig } = engineRequests(folder);
    const none = getEngineConfig() as { rev: string; exists: boolean };
    expect(none.exists).toBe(false);
    writeFileSync(engineConfigPathOf(folder), JSON.stringify(validEngineFile));
    const first = getEngineConfig() as { rev: string; exists: boolean };
    expect(first.exists).toBe(true);
    expect(first.rev).not.toBe(none.rev);
    expect((getEngineConfig() as { rev: string }).rev).toBe(first.rev);
    writeFileSync(engineConfigPathOf(folder), JSON.stringify({ ...validEngineFile, pollIntervalMinutes: 9 }));
    expect((getEngineConfig() as { rev: string }).rev).not.toBe(first.rev);
    writeFileSync(engineConfigPathOf(folder), '[1]');
    expect(() => getEngineConfig()).toThrow(expect.objectContaining({ code: 'config.problem' }));
  } finally {
    rmSync(folder, { recursive: true, force: true });
  }
});

test('engineConfigRev is the revision getEngineConfig answers, moves with the file, and says what is wrong with a file the engine would not load instead of throwing', () => {
  const folder = mkdtempSync(join(tmpdir(), 'cg-'));
  try {
    addProjects(folder, validEngineRepos);
    writeFileSync(engineConfigPathOf(folder), JSON.stringify(validEngineFile));
    const { getEngineConfig } = engineRequests(folder);
    const first = engineConfigRev(folder);
    expect(first).toBe((getEngineConfig() as { rev: string }).rev);
    writeFileSync(engineConfigPathOf(folder), JSON.stringify({ ...validEngineFile, pollIntervalMinutes: 9 }));
    expect(engineConfigRev(folder)).not.toBe(first);
    writeFileSync(engineConfigPathOf(folder), '[1]');
    expect(engineConfigRev(folder)).not.toBe(first);
  } finally {
    rmSync(folder, { recursive: true, force: true });
  }
});

test('a write of engine.json says so once it is written, and a refused one says nothing', async () => {
  const folder = mkdtempSync(join(tmpdir(), 'cg-'));
  try {
    addProjects(folder, validEngineRepos);
    writeFileSync(engineConfigPathOf(folder), JSON.stringify(validEngineFile));
    let told = 0;
    const { editBehavior } = engineRequests(folder, undefined, () => void told++);
    await editBehavior({ changes: { pollIntervalMinutes: 2.5 } });
    expect(told).toBe(1);
    await expect(Promise.resolve().then(() => editBehavior({ changes: { pollIntervalMinutes: -1 } }))).rejects.toThrow();
    expect(told).toBe(1);
  } finally {
    rmSync(folder, { recursive: true, force: true });
  }
});

test('listWatchedRepos says null for a folder with no engine.json and refuses one that cannot be read', async () => {
  const folder = mkdtempSync(join(tmpdir(), 'cg-'));
  try {
    const { listWatchedRepos } = engineRequests(folder);
    expect(await listWatchedRepos()).toEqual({ repos: null, engineRunning: false });
    writeFileSync(engineConfigPathOf(folder), 'not json');
    await expect(listWatchedRepos()).rejects.toThrow();
  } finally {
    rmSync(folder, { recursive: true, force: true });
  }
});

test('the editBehavior request and reply equal engine-edit-behavior.json', async () => {
  await golden('engine-edit-behavior', {
    cmd: 'editBehavior',
    changes: { pollIntervalMinutes: 2.5, logLevel: 'debug', finishedWindowDays: 15, limits: { maxConcurrentEpics: 3, maxReviews: 8, maxLeadRounds: 4, maxExecutionRetries: 3, maxExecutionHours: 'unlimited', githubCallTimeoutSeconds: 30 } },
  });
});

test('the editRole request and reply equal engine-edit-role.json', async () => {
  await golden('engine-edit-role', { cmd: 'editRole', role: 'reviewer', changes: { identity: { kind: 'forge', agent: 'nova' }, provider: 'codex', model: 'gpt-5', effort: null } });
});

test('the editRepoRole request and reply equal engine-edit-repo-role.json', async () => {
  await golden('engine-edit-repo-role', { cmd: 'editRepoRole', repo: 'acme/web', role: 'reviewer', fields: { profile: 'author-bot', model: 'qwen3-coder', effort: 'high', persona: { name: 'Rex' } } });
});

test('the editPersona request and reply equal engine-edit-persona.json', async () => {
  await golden('engine-edit-persona', { cmd: 'editPersona', role: 'author', name: 'Ada', prompt: null });
});

test('the editFailover request and reply equal engine-edit-failover.json', async () => {
  await golden('engine-edit-failover', { cmd: 'editFailover', role: 'author', first: { provider: 'codex', model: 'gpt-5', effort: 'high' }, second: { provider: 'agy' } });
});

test('the editSkills request and reply equal engine-edit-skills.json', async () => {
  await golden('engine-edit-skills', { cmd: 'editSkills', role: 'author', skills: { ship: '/my-ship', fix: 'my-fix' } });
});

test('the setLeadReviewer requests, on and off, and their replies equal engine-set-lead-reviewer.json and engine-set-lead-reviewer-off.json', async () => {
  await golden('engine-set-lead-reviewer', { cmd: 'setLeadReviewer', draft: { identity: { kind: 'gh' }, provider: 'claude', model: 'opus', effort: 'max' } });
  await golden('engine-set-lead-reviewer-off', { cmd: 'setLeadReviewer', draft: null });
});

test('the setOrchestratorProfile request and reply equal engine-set-orchestrator-profile.json', async () => {
  await golden('engine-set-orchestrator-profile', { cmd: 'setOrchestratorProfile', name: 'author-bot' });
});

test('the addExtraReviewer request and reply equal engine-add-extra-reviewer.json', async () => {
  await golden('engine-add-extra-reviewer', { cmd: 'addExtraReviewer', draft: { name: 'Seguridad API', type: 'security', identity: { kind: 'forge', agent: 'nova' }, provider: 'claude', model: 'sonnet', effort: 'high' } });
});

// The file the requests that point at an extra reviewer start from: two of them, the first with its persona and its own failover steps.
const withExtraReviewers = {
  ...validEngineFile,
  agents: {
    ...validEngineFile.agents,
    extraReviewers: {
      'seguridad-api': { type: 'security', name: 'Seguridad API', profile: 'author-bot', provider: 'claude', model: 'sonnet', effort: 'high', persona: { name: 'Sentinel', prompt: 'Busca fallas de seguridad.' }, failover: [{ provider: 'codex', model: 'gpt-5' }] },
      usabilidad: { type: 'ux', name: 'Usabilidad', profile: 'reviewer-bot', provider: 'claude', model: 'opus' },
    },
  },
};

test('the removeExtraReviewer request and reply equal engine-remove-extra-reviewer.json', async () => {
  await golden('engine-remove-extra-reviewer', { cmd: 'removeExtraReviewer', key: 'seguridad-api' }, withExtraReviewers);
});

test('the editRole request that points at an extra reviewer and its reply equal engine-edit-extra-reviewer-role.json', async () => {
  await golden(
    'engine-edit-extra-reviewer-role',
    { cmd: 'editRole', role: { extraReviewer: 'seguridad-api' }, changes: { name: 'Seguridad del front', type: 'frontend-security', identity: { kind: 'forge', agent: 'nova' }, provider: 'codex', model: 'gpt-5-codex', effort: null } },
    withExtraReviewers,
  );
});

test('the editPersona request that points at an extra reviewer and its reply equal engine-edit-extra-reviewer-persona.json', async () => {
  await golden('engine-edit-extra-reviewer-persona', { cmd: 'editPersona', role: { extraReviewer: 'seguridad-api' }, name: 'Centinela', prompt: null }, withExtraReviewers);
});

test('the editFailover request that points at an extra reviewer and its reply equal engine-edit-extra-reviewer-failover.json', async () => {
  await golden('engine-edit-extra-reviewer-failover', { cmd: 'editFailover', role: { extraReviewer: 'seguridad-api' }, first: { provider: 'agy', model: 'gemini', effort: 'low' }, second: null }, withExtraReviewers);
});

test('the setRepoExtraReviewers requests, its own list, none and the key taken out, and their replies equal engine-set-repo-extra-reviewers.json, -none.json and -global.json', async () => {
  const sec = { type: 'security', name: 'Seguridad API', profile: 'author-bot', provider: 'claude', model: 'sonnet', effort: 'high' };
  await golden('engine-set-repo-extra-reviewers', { cmd: 'setRepoExtraReviewers', repo: 'acme/web', reviewers: { 'seguridad-api': sec, usabilidad: { type: 'ux', name: 'Usabilidad', profile: 'reviewer-bot', provider: 'codex', model: 'gpt-5' } } });
  await golden('engine-set-repo-extra-reviewers-none', { cmd: 'setRepoExtraReviewers', repo: 'acme/web', reviewers: {} });
  await golden('engine-set-repo-extra-reviewers-global', { cmd: 'setRepoExtraReviewers', repo: 'acme/web', reviewers: null }, {
    ...validEngineFile,
    repos: [validEngineFile.repos[0], { name: 'acme/web', agents: { author: { model: 'opus' }, extraReviewers: { 'seguridad-api': sec } } }],
  });
});
