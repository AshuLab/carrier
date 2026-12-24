import { describe, expect, test } from 'vitest';
import { loadWithProviders } from './testing.ts';
import { resolveRepoConfig } from './resolve.ts';

const base = {
  repos: [{ name: 'AshuLab/carrier' }],
  profiles: { a: { kind: 'gh' }, b: { kind: 'gh' }, c: { kind: 'gh' } },
  orchestratorProfile: 'a',
  providers: {
    claude: { harness: 'claude' },
    codex: { harness: 'codex' },
    local: { harness: 'codex', provider: 'ollama', configDir: '/srv/codex' },
  },
  agents: {
    author: { profile: 'a', provider: 'claude', model: 'm1' },
    reviewer: { profile: 'b', provider: 'codex', model: 'm2' },
  },
};
const resolvedAuthor = { profile: 'a', option: 'claude', providerName: 'claude', harness: 'claude', model: 'm1' };
const resolvedReviewer = { profile: 'b', option: 'codex', providerName: 'codex', harness: 'codex', model: 'm2' };

const load = (user: object) => loadWithProviders({ ...base, ...user });
const resolveFirst = (user: object) => {
  const result = load(user);
  if (!result.ok) throw new Error(JSON.stringify(result.errors));
  return resolveRepoConfig(result.config, result.config.repos[0]!);
};

describe('resolveRepoConfig', () => {
  test('the runtime keys of an account reach the role that names it', () => {
    const runtime = { command: '/opt/claude', autoCompact: 'auto', idleCompaction: false, launchArgs: ['--chrome'] };
    const { agents } = resolveFirst({ providers: { ...base.providers, claude: { harness: 'claude', ...runtime } } });
    expect(agents.author).toEqual({ ...resolvedAuthor, ...runtime });
    expect(agents.reviewer).toEqual(resolvedReviewer);
  });
});

describe('profile separation', () => {
  test('the same profile after a repo override is accepted: that repo runs as shared and another with none as separate', () => {
    const result = load({ profiles: { a: { kind: 'forge', agent: 'x' }, b: { kind: 'forge', agent: 'y' } }, repos: [{ name: 'x/y', agents: { reviewer: { profile: 'a' } } }, { name: 'x/z' }] });
    if (!result.ok) throw new Error(JSON.stringify(result.errors));
    expect(result.config.repos.map((repo) => resolveRepoConfig(result.config, repo).sharedIdentity)).toEqual([true, false]);
  });
});

test('a repo persona replaces the global one of that role whole', () => {
  const global = { author: { ...base.agents.author, persona: { name: 'Ada', prompt: 'Be terse.' } }, reviewer: { ...base.agents.reviewer, persona: { name: 'Rex' } } };
  const { agents } = resolveFirst({ agents: global, repos: [{ name: 'x/y', agents: { author: { persona: { prompt: 'Be verbose.' } } } }] });
  expect(agents.author.persona).toEqual({ prompt: 'Be verbose.' });
  expect(agents.reviewer.persona).toEqual({ name: 'Rex' });
  expect(resolveFirst({ agents: global }).agents.author.persona).toEqual({ name: 'Ada', prompt: 'Be terse.' });
});

test('a repo that overrides only the effort gets it, with every other field inherited', () => {
  const global = { author: { ...base.agents.author, effort: 'low' }, reviewer: base.agents.reviewer };
  const { agents } = resolveFirst({ agents: global, repos: [{ name: 'x/y', agents: { author: { effort: 'max' } } }] });
  expect(agents.author).toMatchObject({ ...resolvedAuthor, effort: 'max' });
  expect(resolveFirst({ agents: global }).agents.author.effort).toBe('low');
  expect(resolveFirst({}).agents.author).not.toHaveProperty('effort');
});

describe('resolveRepoConfig skills', () => {
  test('the epic\'s config carries the skills resolved for the repo: role over repo over global over Solve\'s', () => {
    const resolved = resolveFirst({
      skills: { ship: 'g-ship', fix: 'g-fix', refine: { sharpen: 'g-sharpen' } },
      agents: { ...base.agents, reviewer: { ...base.agents.reviewer, skills: { review: { review: 'role-review' } } } },
      repos: [{ name: 'AshuLab/carrier', skills: { fix: 'r-fix', refine: { spec: 'r-spec' }, review: { publish: null } }, agents: { author: { skills: { ship: 'role-ship' } } } }],
    });
    expect(resolved.skills).toEqual({
      triage: { name: 'triage', named: false },
      refine: { sharpen: { name: 'g-sharpen', named: true }, spec: { name: 'r-spec', named: true }, tickets: { name: 'to-tickets', named: false } },
      ship: { name: 'role-ship', named: true },
      review: { review: { name: 'role-review', named: true }, publish: null },
      fix: { name: 'r-fix', named: true },
    });
  });

  test('the lead\'s and each extra reviewer\'s skills are resolved for the epic, the lead only when there is a lead', () => {
    expect(resolveFirst({}).skills).not.toHaveProperty('lead');
    const resolved = resolveFirst({
      skills: { review: { review: 'g-review', publish: null }, lead: { review: 'g-lead' } },
      agents: {
        ...base.agents,
        leadReviewer: { profile: 'c', provider: 'claude', model: 'm3', skills: { lead: { publish: 'own-post' } } },
        extraReviewers: {
          'seguridad-api': { type: 'security', name: 'Seguridad API', profile: 'c', provider: 'local', model: 'm4', skills: { review: { review: 'mine' } }, failover: [{ provider: 'codex' }] },
          usabilidad: { type: 'ux', name: 'Usabilidad', profile: 'b', provider: 'codex', model: 'm5' },
        },
      },
    });
    expect(resolved.skills!.lead).toEqual({ review: { name: 'g-lead', named: true }, publish: { name: 'own-post', named: true } });
    // the map's order, each reviewer carrying its key, name and type
    expect(resolved.agents.extraReviewers).toEqual([
      { key: 'seguridad-api', name: 'Seguridad API', type: 'security', profile: 'c', option: 'local', providerName: 'local', harness: 'codex', provider: 'ollama', configDir: '/srv/codex', model: 'm4', skills: { review: { name: 'mine', named: true }, publish: null }, failover: [{ provider: 'codex' }], sharedIdentity: true },
      { ...resolvedReviewer, key: 'usabilidad', name: 'Usabilidad', type: 'ux', profile: 'b', model: 'm5', skills: { review: { name: 'g-review', named: true }, publish: null }, sharedIdentity: true },
    ]);
  });

  test('an extra reviewer is saved as sharing the author\'s identity only when its profile is the same account', () => {
    const resolved = resolveFirst({
      profiles: { ...base.profiles, bot: { kind: 'forge', agent: 'reviewer-bot' } },
      agents: { ...base.agents, extraReviewers: { one: { type: 'general', name: 'One', profile: 'bot', provider: 'codex', model: 'm4' }, two: { type: 'general', name: 'Two', profile: 'a', provider: 'codex', model: 'm5' } } },
    });
    expect(resolved.agents.extraReviewers!.map((e) => e.sharedIdentity)).toEqual([undefined, true]);
  });
  test('the reviewers of an epic are a list in the order of the map, each with its key, name and type, and a repo\'s map replaces the global one whole', () => {
    const entry = (name: string, type: string, model = 'm4') => ({ type, name, profile: 'c', provider: 'codex', model });
    const result = load({
      agents: { ...base.agents, extraReviewers: { zeta: entry('Zeta', 'ux'), alfa: entry('Alfa', 'security'), mid: entry('Mid', 'ux') } },
      repos: [{ name: 'A/global' }, { name: 'A/own', agents: { extraReviewers: { mine: entry('Mine', 'general', 'own') } } }, { name: 'A/none', agents: { extraReviewers: {} } }],
    });
    if (!result.ok) throw new Error(JSON.stringify(result.errors));
    const [global, own, none] = result.config.repos.map((repo) => resolveRepoConfig(result.config, repo).agents.extraReviewers);
    expect(global!.map(({ key, name, type }) => [key, name, type])).toEqual([['zeta', 'Zeta', 'ux'], ['alfa', 'Alfa', 'security'], ['mid', 'Mid', 'ux']]);
    expect(own!.map(({ key, name, type, model }) => [key, name, type, model])).toEqual([['mine', 'Mine', 'general', 'own']]);
    expect(none).toBeUndefined();
  });

  test('the lead is saved as sharing the author\'s identity only when its profile is the same account', () => {
    const profiles = { ...base.profiles, bot: { kind: 'forge', agent: 'reviewer-bot' } };
    const lead = (profile: string) => resolveFirst({ profiles, agents: { ...base.agents, leadReviewer: { profile, provider: 'claude', model: 'm3' } } }).agents.leadReviewer;
    expect(lead('bot')).not.toHaveProperty('sharedIdentity');
    expect(lead('a')).toMatchObject({ profile: 'a', sharedIdentity: true });
  });
});
