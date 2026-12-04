import { mkdtempSync, readdirSync, rmSync } from 'node:fs';
import { homedir, tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, describe, expect, test } from 'vitest';
import { engineConfigPathOf } from './places.ts';
import { projectFinder } from './project-origin.ts';
import { readProjectsFile } from './projects.ts';
import { userConfigJsonSchema } from './json-schema.ts';
import { defaults, loadConfig } from './load.ts';
import { resolveRepoConfig } from './resolve.ts';
import { loadProviders } from './providers.ts';
import { addProjects, loadWithProviders } from './testing.ts';

const valid = {
  repos: [{ name: 'AshuLab/carrier' }],
  profiles: { 'author-bot': { kind: 'forge', agent: 'artanis-agent' }, 'reviewer-bot': { kind: 'gh' } },
  orchestratorProfile: 'author-bot',
  providers: { claude: { harness: 'claude' }, codex: { harness: 'codex' } },
  agents: {
    author: { profile: 'author-bot', provider: 'claude', model: 'm' },
    reviewer: { profile: 'reviewer-bot', provider: 'codex', model: 'm' },
  },
};

const load = (user: object) => loadWithProviders({ ...valid, ...user });
const errorsOf = (user: object) => {
  const result = load(user);
  if (result.ok) throw new Error('expected invalid config');
  return result.errors;
};

describe('merge', () => {
  test('logLevel defaults to info, accepts a library level and rejects anything else', () => {
    expect(load({})).toMatchObject({ ok: true, config: { logLevel: 'info' } });
    expect(load({ logLevel: 'debug' })).toMatchObject({ ok: true, config: { logLevel: 'debug' } });
    expect(errorsOf({ logLevel: 'loud' }).map((e) => e.path)).toEqual(['logLevel']);
  });

  test('applies defaults when the user omits them', () => {
    const result = load({});
    expect(result).toMatchObject({ ok: true, config: { pollIntervalMinutes: 5, limits: defaults.limits } });
  });

  test('limits.optionChoiceSeconds is refused naming the key and saying an epic starts at once on its roles', () => {
    const errors = errorsOf({ limits: { optionChoiceSeconds: 15 } });
    expect(errors.map((e) => e.path)).toEqual(['limits']);
    expect(errors[0]!.message).toContain('limits.optionChoiceSeconds is gone');
    expect(errors[0]!.message).toContain('starts at once on its roles');
  });

  test('merges objects field by field', () => {
    const result = load({ limits: { maxReviews: 9 } });
    expect(result).toMatchObject({ ok: true, config: { limits: { ...defaults.limits, maxReviews: 9 } } });
  });

  test('replaces simple values', () => {
    expect(load({ pollIntervalMinutes: 1 })).toMatchObject({ ok: true, config: { pollIntervalMinutes: 1 } });
  });

  test('replaces lists whole', () => {
    const repos = [{ name: 'a/b' }];
    const { providers, ...file } = valid;
    const base = { ...defaults, ...file, repos: [{ name: 'x/y' }, { name: 'z/w' }] };
    expect(loadConfig(base, { repos }, providers as never)).toMatchObject({ ok: true, config: { repos } });
  });

  test('rejects an incompatible type without converting it', () => {
    expect(errorsOf({ limits: { maxReviews: '5' } })).toEqual([
      { path: 'limits.maxReviews', message: expect.any(String) },
    ]);
  });

  test('rejects a non-object config file', () => {
    expect(loadConfig(defaults, 'nope')).toMatchObject({ ok: false, errors: [{ path: '(root)' }] });
  });
});

describe('invalid config', () => {
  test('missing required fields are all listed at once', () => {
    const paths = loadConfig(defaults, {}) as { errors: { path: string }[] };
    expect(paths.errors.map((e) => e.path).sort()).toEqual(['agents', 'profiles', 'repos']);
  });

  test('no repos yet is allowed', () => {
    expect(load({ repos: [] }).ok).toBe(true);
  });

  test('wrong type', () => {
    expect(errorsOf({ pollIntervalMinutes: 'soon' }).map((e) => e.path)).toEqual(['pollIntervalMinutes']);
  });

  test('finishedWindowDays defaults to 15 and accepts 1 and 30', () => {
    expect(load({})).toMatchObject({ ok: true, config: { finishedWindowDays: 15 } });
    expect(load({ finishedWindowDays: 1 })).toMatchObject({ ok: true, config: { finishedWindowDays: 1 } });
    expect(load({ finishedWindowDays: 30 })).toMatchObject({ ok: true, config: { finishedWindowDays: 30 } });
  });

  test.each([0, 31, 7.5, '7'])('finishedWindowDays %j is refused and the error names the field', (value) => {
    expect(errorsOf({ finishedWindowDays: value }).map((e) => e.path)).toEqual(['finishedWindowDays']);
  });

  test('maxConcurrentEpics 0', () => {
    expect(errorsOf({ limits: { maxConcurrentEpics: 0 } }).map((e) => e.path)).toEqual(['limits.maxConcurrentEpics']);
  });

  test.each([0, -1, 1.5, 'forever'])('maxExecutionHours %j', (value) => {
    expect(errorsOf({ limits: { maxExecutionHours: value } }).map((e) => e.path)).toEqual(['limits.maxExecutionHours']);
  });

  test.each([0, -1, 1.5, 'forever'])('idleMinutes %j', (value) => {
    expect(errorsOf({ limits: { idleMinutes: value } }).map((e) => e.path)).toEqual(['limits.idleMinutes']);
  });

  test('idleMinutes has no default and a positive whole number is accepted', () => {
    expect(defaults.limits).not.toHaveProperty('idleMinutes');
    expect(load({ limits: { idleMinutes: 45 } }).ok).toBe(true);
    const limits = userConfigJsonSchema().properties!.limits!;
    expect(limits.properties).toHaveProperty('idleMinutes');
    expect(limits.required ?? []).not.toContain('idleMinutes');
  });

  test('maxLeadRounds is 3 by default, a positive whole number, and not required of the file', () => {
    expect(defaults.limits.maxLeadRounds).toBe(3);
    expect(load({})).toMatchObject({ ok: true, config: { limits: { maxLeadRounds: 3 } } });
    expect(load({ limits: { maxLeadRounds: 1 } })).toMatchObject({ ok: true, config: { limits: { maxLeadRounds: 1 } } });
    for (const value of [0, -1, 1.5, '3']) expect(errorsOf({ limits: { maxLeadRounds: value } }).map((e) => e.path)).toEqual(['limits.maxLeadRounds']);
    expect(userConfigJsonSchema().properties!.limits!.required ?? []).not.toContain('maxLeadRounds');
  });

  test('autoResume is off and autoResumeMaxHours is 12 by default, and both are checked', () => {
    expect(defaults.limits).toMatchObject({ autoResume: false, autoResumeMaxHours: 12 });
    expect(load({ limits: { autoResume: true, autoResumeMaxHours: 0.5 } }).ok).toBe(true);
    expect(errorsOf({ limits: { autoResume: 'yes' } }).map((e) => e.path)).toEqual(['limits.autoResume']);
    for (const value of [0, -1, '12']) expect(errorsOf({ limits: { autoResumeMaxHours: value } }).map((e) => e.path)).toEqual(['limits.autoResumeMaxHours']);
    const limits = userConfigJsonSchema().properties!.limits!;
    expect(limits.required ?? []).not.toContain('autoResume');
    expect(limits.required ?? []).not.toContain('autoResumeMaxHours');
  });

  test('unknown profile references', () => {
    const errors = errorsOf({
      orchestratorProfile: 'ghost',
      agents: { ...valid.agents, reviewer: { ...valid.agents.reviewer, profile: 'phantom' } },
    });
    expect(errors).toEqual([
      { path: 'orchestratorProfile', message: expect.stringContaining('ghost') },
      { path: 'agents.reviewer.profile', message: expect.stringContaining('phantom') },
    ]);
  });

  test('reports every error together', () => {
    const errors = errorsOf({ limits: { maxConcurrentEpics: 0, maxExecutionHours: 0 }, orchestratorProfile: 'ghost' });
    expect(errors.map((e) => e.path).sort()).toEqual([
      'limits.maxConcurrentEpics',
      'limits.maxExecutionHours',
      'orchestratorProfile',
    ]);
  });
});

describe('labels', () => {
  test('default to solve:epic and solve:epic:ready for Solve and carrier:status:* for Carrier, and take another name per role, trimmed', () => {
    expect(load({})).toMatchObject({ ok: true, config: { labels: { epic: 'solve:epic', ready: 'solve:epic:ready', running: 'carrier:status:running', readyForTest: 'carrier:status:ready-for-test', needsHuman: 'carrier:status:needs-human' } } });
    expect(load({ labels: { ready: '  carrier go ', running: 'carrier:busy' } })).toMatchObject({ ok: true, config: { labels: { epic: 'solve:epic', ready: 'carrier go', running: 'carrier:busy', needsHuman: 'carrier:status:needs-human' } } });
  });

  test.each([
    ['empty', ''],
    ['blank', '   '],
    ['a comma, which splits the GitHub query', 'a,b'],
    ['a line break', 'a\nb'],
    ['a tab', 'a\tb'],
    ['a control character', 'a\u0000b'],
    ['over 50 characters', 'x'.repeat(51)],
    ['not a string', 7],
  ])('refuses %s', (_why, ready) => {
    expect(errorsOf({ labels: { ready } }).map((e) => e.path)).toContain('labels.ready');
  });

  test('refuses two roles on one label, whatever the case, naming the second', () => {
    expect(errorsOf({ labels: { ready: 'carrier:status:running' } })).toEqual([{ path: 'labels.running', message: 'is the same label as labels.ready: each role needs its own' }]);
    expect(errorsOf({ labels: { needsHuman: 'Solve:Epic' } }).map((e) => e.path)).toEqual(['labels.needsHuman']);
  });

  test('take a label per stage and per kind of stop, none by default', () => {
    const { labels } = (load({}) as { config: { labels: object } }).config;
    expect(labels).not.toHaveProperty('stages');
    expect(labels).not.toHaveProperty('reasons');
    expect(load({ labels: { stages: { review: 'c:reviewing' }, reasons: { review_limit: 'c:rounds', timeout: 'c:slow', engine_error: 'c:engine' } } })).toMatchObject({
      ok: true,
      config: { labels: { stages: { review: 'c:reviewing' }, reasons: { review_limit: 'c:rounds', timeout: 'c:slow', engine_error: 'c:engine' } } },
    });
  });

  test('refuse a stage or a kind of stop the engine does not have, and a label shared across groups', () => {
    expect(errorsOf({ labels: { stages: { build: 'x' } } }).map((e) => e.path)[0]).toMatch(/^labels\.stages/);
    expect(errorsOf({ labels: { reasons: { tired: 'x' } } }).map((e) => e.path)[0]).toMatch(/^labels\.reasons/);
    expect(errorsOf({ labels: { stages: { fix: 'Carrier:Status:Running' } } })).toEqual([{ path: 'labels.stages.fix', message: 'is the same label as labels.running: each role needs its own' }]);
    expect(errorsOf({ labels: { stages: { ship: 'same' }, reasons: { auth: 'SAME' } } })).toEqual([{ path: 'labels.reasons.auth', message: 'is the same label as labels.stages.ship: each role needs its own' }]);
  });

  test('the lead is a stage a label can name, with the distinctness rule of the others', () => {
    expect(load({ labels: { stages: { review: 'c:reviewing', lead: 'carrier:stage:lead-reviewing' } } })).toMatchObject({ ok: true, config: { labels: { stages: { lead: 'carrier:stage:lead-reviewing' } } } });
    expect(errorsOf({ labels: { stages: { lead: 'Carrier:Status:Running' } } })).toEqual([{ path: 'labels.stages.lead', message: 'is the same label as labels.running: each role needs its own' }]);
    expect(errorsOf({ labels: { stages: { review: 'same', lead: 'SAME' } } })).toEqual([{ path: 'labels.stages.lead', message: 'is the same label as labels.stages.review: each role needs its own' }]);
    expect(errorsOf({ labels: { stages: { lead: 'x' }, reasons: { lead_limit: 'X' } } }).map((e) => e.path)).toEqual(['labels.reasons.lead_limit']);
  });

  test('refuses an unknown role', () => {
    expect(errorsOf({ labels: { queued: 'x' } }).map((e) => e.path)).toContain('labels');
  });
});

describe('maxExecutionHours', () => {
  test('"unlimited" is valid', () => {
    expect(load({ limits: { maxExecutionHours: 'unlimited' } }).ok).toBe(true);
  });
});

describe('sharing is derived', () => {
  const same = { profiles: { me: { kind: 'gh' }, bot: { kind: 'gh' } }, orchestratorProfile: 'me', providers: { claude: { harness: 'claude' }, codex: { harness: 'codex' } }, agents: { author: { profile: 'me', provider: 'claude', model: 'm' }, reviewer: { profile: 'me', provider: 'codex', model: 'm' } } };

  test('the same profile for both roles, or for the author and the lead reviewer, loads: there is no key to say it', () => {
    expect(load(same).ok).toBe(true);
    expect(load({ agents: { ...valid.agents, leadReviewer: { profile: 'author-bot', provider: 'claude', model: 'm' } } }).ok).toBe(true);
    const perRepo = { ...valid, repos: [{ name: 'a/one' }, { name: 'a/two', agents: { reviewer: { profile: 'author-bot' } } }] };
    expect(loadWithProviders(perRepo).ok).toBe(true);
  });

  test.each(['separate', 'shared', 'both', '', true])('an identities key of %j is refused, naming the key and saying sharing is derived', (identities) => {
    expect(errorsOf({ identities })).toEqual([{ path: 'identities', message: expect.stringContaining('shared when its author and reviewer resolve to the same account') }]);
  });

  test('profiles that are not declared are still refused', () => {
    expect(errorsOf({ ...same, orchestratorProfile: 'ghost' }).map((e) => e.path)).toEqual(['orchestratorProfile']);
    expect(errorsOf({ agents: { ...valid.agents, leadReviewer: { profile: 'phantom', provider: 'claude', model: 'm' } } })).toEqual([{ path: 'agents.leadReviewer.profile', message: expect.stringContaining('phantom') }]);
    expect(errorsOf({ agents: { ...valid.agents, leadReviewer: { profile: 'reviewer-bot', provider: 'phantom', model: 'm' } } })).toEqual([{ path: 'agents.leadReviewer.provider', message: expect.stringContaining('phantom') }]);
  });
});

describe('what a repo\'s page writes under repos[].agents', () => {
  const inRepo = (agents: object) => ({ repos: [{ name: 'AshuLab/carrier', agents }] });

  test.each([
    ['only a persona', { reviewer: { persona: { name: 'Rex', prompt: 'Be strict.' } } }],
    ['only a persona with a name', { reviewer: { persona: { name: 'Rex' } } }],
    ['only a persona with a prompt', { reviewer: { persona: { prompt: 'Be strict.' } } }],
    ['only a model', { reviewer: { model: 'qwen3-coder' } }],
    ['only an account', { reviewer: { provider: 'claude' } }],
    ['only an effort', { reviewer: { effort: 'xhigh' } }],
    ['only a profile', { reviewer: { profile: 'author-bot' } }],
    ['a role with no field', { reviewer: {} }],
    ['no role at all', {}],
    ['an identity equal to the other role\'s', { author: { profile: 'reviewer-bot' } }],
  ])('%s loads', (_, agents) => {
    expect(load(inRepo(agents)).ok).toBe(true);
  });

  test('an unknown profile or account is refused naming the key', () => {
    expect(errorsOf(inRepo({ reviewer: { profile: 'ghost' } }))).toEqual([{ path: 'repos.0.agents.reviewer.profile', message: expect.stringContaining('ghost') }]);
    expect(errorsOf(inRepo({ author: { provider: 'ghost' } }))).toEqual([{ path: 'repos.0.agents.author.provider', message: expect.stringContaining('ghost') }]);
  });
});

describe('what the Roles page writes under agents.<role> and profiles', () => {
  const author = valid.agents.author;
  const bot = { kind: 'forge', agent: 'spare' };

  const written: [string, object][] = [
    ['a bot chosen for the author', { profiles: { ...valid.profiles, spare: bot }, agents: { ...valid.agents, author: { ...author, profile: 'spare' } } }],
    ['the person\'s login chosen for the author', { profiles: { ...valid.profiles, gh: { kind: 'gh' } }, agents: { ...valid.agents, author: { ...author, profile: 'gh' } } }],
    ['another account', { agents: { ...valid.agents, author: { ...author, provider: 'codex' } } }],
    ['another model', { agents: { ...valid.agents, author: { ...author, model: 'gpt-5' } } }],
    ['no effort', { agents: { ...valid.agents, author: { ...author } } }],
    ...['low', 'medium', 'high', 'xhigh', 'max'].map((effort): [string, object] => [`effort ${effort}`, { agents: { ...valid.agents, author: { ...author, effort } } }]),
    ['the same bot for both roles', { profiles: { ...valid.profiles, spare: bot }, agents: { author: { ...author, profile: 'spare' }, reviewer: { ...valid.agents.reviewer, profile: 'spare' } } }],
    ['two names for the same bot', { profiles: { ...valid.profiles, one: bot, two: bot }, agents: { author: { ...author, profile: 'one' }, reviewer: { ...valid.agents.reviewer, profile: 'two' } } }],
  ];

  test.each(written)('%s loads', (_, user) => {
    expect(load(user).ok).toBe(true);
  });

  test('both roles on one bot, by one name or two, are one account for the engine', () => {
    for (const names of [['spare', 'spare'], ['one', 'two']] as const) {
      const profiles = { ...valid.profiles, spare: bot, one: bot, two: bot };
      const loaded = load({ profiles, agents: { author: { ...author, profile: names[0] }, reviewer: { ...valid.agents.reviewer, profile: names[1] } } });
      if (!loaded.ok) throw new Error('expected a valid config');
      expect(resolveRepoConfig(loaded.config, loaded.config.repos[0]!).sharedIdentity).toBe(true);
    }
  });
});

describe('orchestratorProfile', () => {
  const { orchestratorProfile: _, ...withoutOrchestrator } = valid;

  test('left out, it is the author\'s profile', () => {
    expect(loadWithProviders(withoutOrchestrator)).toMatchObject({ ok: true, config: { orchestratorProfile: 'author-bot' } });
  });

  test('given, it is kept', () => {
    expect(load({ orchestratorProfile: 'reviewer-bot' })).toMatchObject({ ok: true, config: { orchestratorProfile: 'reviewer-bot' } });
  });
});

describe('root', () => {
  test('is an unknown key like any other, and the same config without it loads', () => {
    expect(errorsOf({ root: '~/work' })).toEqual([{ path: '(root)', message: 'Unrecognized key: "root"' }]);
    expect(load({})).toMatchObject({ ok: true });
  });
});

describe('the config\'s place', () => {
  test('is engine.json in the Carrier folder, wherever that is', () => {
    const before = process.env.CARRIER_HOME;
    try {
      process.env.CARRIER_HOME = '/tmp/some-home';
      expect(engineConfigPathOf()).toBe('/tmp/some-home/engine.json');
      delete process.env.CARRIER_HOME;
      expect(engineConfigPathOf()).toBe(join(homedir(), '.carrier', 'engine.json'));
    } finally {
      if (before === undefined) delete process.env.CARRIER_HOME;
      else process.env.CARRIER_HOME = before;
    }
  });
});

describe('profiles', () => {
  const withProfile = (profile: unknown) => ({ profiles: { ...valid.profiles, 'author-bot': profile } });

  test('accepts a forge bot and the gh login', () => {
    expect(load({}).ok).toBe(true);
  });

  test.each([
    ['an empty object', {}],
    ['an unknown kind', { kind: 'pat', token: 'x' }],
    ['forge without agent', { kind: 'forge' }],
    ['forge with an empty agent', { kind: 'forge', agent: '' }],
    ['gh with an agent', { kind: 'gh', agent: 'x' }],
    ['a secret next to the kind', { kind: 'forge', agent: 'x', token: 'ghp_secret' }],
    ['a string', 'forge'],
  ])('rejects %s, naming the profile', (_name, profile) => {
    const errors = errorsOf(withProfile(profile));
    expect(errors.length).toBeGreaterThan(0);
    for (const e of errors) expect(e.path).toMatch(/^profiles\.author-bot/);
  });
});

describe('repos', () => {
  test('rejects two repos with the same folder name in different organizations', () => {
    const errors = errorsOf({ repos: [{ name: 'AshuLab/demo' }, { name: 'other/Demo' }] });
    expect(errors.map((e) => e.path)).toEqual(['repos.1.name']);
    expect(errors[0]!.message).toContain('AshuLab/demo');
    expect(load({ repos: [{ name: 'AshuLab/demo' }, { name: 'other/demo2' }] }).ok).toBe(true);
  });

  test('names must be owner/name with plain folder names', () => {
    for (const name of ['demo', '../x', 'a/..', 'a/b/c', '/x']) expect(errorsOf({ repos: [{ name }] }).map((e) => e.path)).toEqual(['repos.0.name']);
  });
});

describe('providers', () => {
  const withProviders = (providers: object, agents: object = valid.agents) => ({ providers, agents });
  const providerPaths = (providers: object, agents?: object) => errorsOf(withProviders(providers, agents)).map((e) => e.path);

  test('roles point at declared providers', () => {
    expect(load({})).toMatchObject({ ok: true, config: { providers: valid.providers, agents: { author: { provider: 'claude' }, reviewer: { provider: 'codex' } } } });
    const result = load({ repos: [{ name: 'AshuLab/carrier', agents: { reviewer: { provider: 'claude' } } }] });
    expect(result).toMatchObject({ ok: true, config: { repos: [{ agents: { reviewer: { provider: 'claude' } } }] } });
  });

  test('a role or a repo override pointing at a provider that is not declared names the field', () => {
    expect(errorsOf({ agents: { ...valid.agents, reviewer: { ...valid.agents.reviewer, provider: 'ghost' } } })).toEqual([{ path: 'agents.reviewer.provider', message: expect.stringContaining('ghost') }]);
    expect(errorsOf({ repos: [{ name: 'x/y', agents: { author: { provider: 'phantom' } } }] })).toEqual([{ path: 'repos.0.agents.author.provider', message: expect.stringContaining('phantom') }]);
  });

  test('the accounts come from providers.json: two of them, and the roles resolve to the harness, model and config folder of the one they name', () => {
    const accounts = loadProviders({ providers: { work: { harness: 'claude', configDir: '/srv/claude-work', model: 'opus' }, spare: { harness: 'codex', configDir: '/srv/codex' } } });
    if (!accounts.ok) throw new Error('expected valid accounts');
    const { providers: _, ...file } = valid;
    const roles = { agents: { author: { profile: 'author-bot', provider: 'work', model: 'm1' }, reviewer: { profile: 'reviewer-bot', provider: 'spare', model: 'm' } } };
    const loaded = loadConfig(defaults, { ...file, ...roles }, accounts.providers);
    if (!loaded.ok) throw new Error(JSON.stringify(loaded.errors));
    expect(loaded.config.providers).toEqual(accounts.providers);
    const { agents } = resolveRepoConfig(loaded.config, loaded.config.repos[0]!);
    expect(agents.author).toMatchObject({ harness: 'claude', model: 'm1', configDir: '/srv/claude-work' });
    expect(agents.reviewer).toMatchObject({ harness: 'codex', model: 'm', configDir: '/srv/codex' });
  });

  test('without providers.json a role that names an account fails as an undeclared one', () => {
    const { providers: _, ...file } = valid;
    const loaded = loadConfig(defaults, file);
    expect(loaded.ok === false && loaded.errors.map((e) => e.path)).toEqual(['agents.author.provider', 'agents.reviewer.provider']);
    expect(loaded.ok === false && loaded.errors[0]!.message).toBe('provider "claude" is not declared in providers');
  });

  test('with no providers.json the config has claude, codex and agy, and a role that names claude loads', () => {
    const { providers: _, ...file } = valid;
    const accounts = loadProviders({});
    if (!accounts.ok) throw new Error('defaults');
    const loaded = loadConfig(defaults, file, accounts.providers);
    expect(loaded).toMatchObject({ ok: true, config: { providers: { claude: { harness: 'claude' }, codex: { harness: 'codex' }, agy: { harness: 'agy' } }, agents: { author: { provider: 'claude' } } } });
  });

  test('the engine accepts the text generators of providers.json and ignores them, and a wrong declaration is refused naming the key', () => {
    const { providers: _, ...file } = valid;
    const accounts = loadProviders({ textGenerators: { local: { kind: 'ollama', model: 'qwen3:8b' } }, textGenerator: 'local' });
    if (!accounts.ok) throw new Error('expected a valid file');
    expect(loadConfig(defaults, file, accounts.providers)).toMatchObject({ ok: true, config: { providers: accounts.providers } });
    expect(loadProviders({ textGenerators: { local: { kind: 'ollama', model: 'm' } }, textGenerator: 'ghost' })).toMatchObject({ ok: false, errors: [{ path: 'textGenerator' }] });
  });

  test('a engine.json that still has `providers` is refused with a message that names providers.json', () => {
    expect(loadConfig(defaults, valid)).toEqual({ ok: false, errors: [{ path: 'providers', message: expect.stringContaining('providers.json') }] });
  });

  test('`option` inside agents.<role> or a repo override is refused with where it went', () => {
    const errors = errorsOf({ agents: { ...valid.agents, author: { ...valid.agents.author, option: 'legacy' } } });
    expect(errors).toEqual([{ path: 'agents.author.option', message: expect.stringMatching(/was replaced by "provider" and "model"/) }]);
  });
});

describe('failover', () => {
  const roles = (author: unknown) => ({ failover: { roles: { author } } });
  const used = 'a role has failover when its list of steps is not empty';

  test('absent, and an empty list, load: no failover for the role', () => {
    const absent = load({});
    expect(absent.ok && absent.config.failover).toBeUndefined();
    expect(load(roles([]))).toMatchObject({ ok: true, config: { failover: { roles: { author: [] } } } });
  });

  test('steps with a provider and an optional model, and the triggers, load as written', () => {
    const failover = { triggers: ['usage_limit', 'service_down'], roles: { author: [{ provider: 'codex', model: 'gpt-5', effort: 'low' }, { provider: 'claude', model: 'haiku' }], leadReviewer: [{ provider: 'claude' }] } };
    expect(load({ failover })).toMatchObject({ ok: true, config: { failover } });
  });

  // One row per refusal: the input, the path of the error and a part of its message.
  test.each([
    ['failover.enabled', { failover: { enabled: true, roles: { author: [{ provider: 'codex' }] } } }, 'failover', used],
    ['failover.default', { failover: { default: ['codex'] } }, 'failover', used],
    ['a step given as a string', roles(['codex']), 'failover.roles.author.0', 'a failover step is { "provider"'],
    ['a step with an empty provider', roles([{ provider: '' }]), 'failover.roles.author.0.provider', ''],
    ['a step with an empty model', roles([{ provider: 'codex', model: '' }]), 'failover.roles.author.0.model', ''],
    ['a step repeated in its list', roles([{ provider: 'codex' }, { provider: 'claude', model: 'x' }, { provider: 'claude', model: 'x' }]), 'failover.roles.author.2', 'repeats another step'],
    ['a step equal to the role\'s own provider and model', roles([{ provider: 'codex' }, { provider: 'claude', model: 'm' }]), 'failover.roles.author.1', "the role's own provider and model"],
    ['a provider that is not declared', roles([{ provider: 'codex' }, { provider: 'ghost' }]), 'failover.roles.author.1.provider', '"ghost" is not declared in providers'],
    ['a provider named like an Object property', roles([{ provider: 'constructor' }]), 'failover.roles.author.0.provider', '"constructor" is not declared in providers'],
    ['an unknown field', { failover: { retries: 2 } }, 'failover', ''],
  ])('%s is refused naming its place', (_, user, path, message) => {
    const errors = errorsOf(user);
    expect(errors.map((e) => e.path)).toEqual([path]);
    expect(errors[0]!.message).toContain(message);
  });

  test('the same provider on another model is a step of its own, and so is the role\'s provider on another model', () => {
    expect(load(roles([{ provider: 'codex', model: 'a' }, { provider: 'codex', model: 'b' }, { provider: 'claude', model: 'other' }])).ok).toBe(true);
  });
});

describe('persona', () => {
  const author = valid.agents.author;
  const withPersona = (persona: unknown) => ({ agents: { ...valid.agents, author: { ...author, persona } } });

  test('an agent takes a persona with a name, a prompt or both, globally and per repo', () => {
    for (const persona of [{ name: 'Ada' }, { prompt: 'Be strict about migrations.' }, { name: 'Ada', prompt: 'Be strict.' }]) {
      expect(load(withPersona(persona))).toMatchObject({ ok: true, config: { agents: { author: { persona } } } });
    }
    expect(load({ repos: [{ name: 'AshuLab/carrier', agents: { reviewer: { persona: { name: 'Rex' } } } }] })).toMatchObject({ ok: true, config: { repos: [{ agents: { reviewer: { persona: { name: 'Rex' } } } }] } });
  });

  test('the name is one trimmed line of 1 to 40 characters', () => {
    expect(load(withPersona({ name: '  Ada  ' }))).toMatchObject({ config: { agents: { author: { persona: { name: 'Ada' } } } } });
    expect(load(withPersona({ name: 'a'.repeat(40) }))).toMatchObject({ ok: true });
    for (const name of ['', '   ', 'Ada\nLovelace', 'Ada\rL', 'a'.repeat(41)]) expect([...new Set(errorsOf(withPersona({ name })).map((e) => e.path))]).toEqual(['agents.author.persona.name']);
  });

  test('the prompt is 1 to 4000 characters', () => {
    expect(load(withPersona({ prompt: 'a'.repeat(4000) }))).toMatchObject({ ok: true });
    for (const prompt of ['', '  ', 'a'.repeat(4001)]) expect(errorsOf(withPersona({ prompt })).map((e) => e.path)).toEqual(['agents.author.persona.prompt']);
  });

  test('a persona is an object with only name and prompt', () => {
    for (const persona of ['Ada', null, ['Ada']]) expect(errorsOf(withPersona(persona)).map((e) => e.path)).toEqual(['agents.author.persona']);
    expect(errorsOf(withPersona({ name: 'Ada', role: 'x' })).map((e) => e.path)).toEqual(['agents.author.persona']);
  });
});

describe('effort', () => {
  const withEffort = (effort: unknown) => ({ agents: { ...valid.agents, author: { ...valid.agents.author, effort } } });
  const inRepo = (effort: unknown) => ({ repos: [{ name: 'AshuLab/carrier', agents: { reviewer: { effort } } }] });

  test('a role takes one of the five levels or none, globally and in a repo', () => {
    for (const effort of ['low', 'medium', 'high', 'xhigh', 'max']) {
      expect(load(withEffort(effort))).toMatchObject({ ok: true, config: { agents: { author: { effort } } } });
      expect(load(inRepo(effort))).toMatchObject({ ok: true });
    }
    expect(load({})).toMatchObject({ ok: true });
  });

  test('anything else is refused naming the key', () => {
    for (const effort of ['Max', '', 'ultra', 3]) {
      expect(errorsOf(withEffort(effort)).map((e) => e.path)).toEqual(['agents.author.effort']);
      expect(errorsOf(inRepo(effort)).map((e) => e.path)).toEqual(['repos.0.agents.reviewer.effort']);
    }
  });
});

describe('chat', () => {
  test('a `chat` section is refused as an unknown key; the sessions service has its own sessions.json', () => {
    const errors = errorsOf({ chat: { agents: {} } });
    expect(errors).toEqual([{ path: '(root)', message: 'Unrecognized key: "chat"' }]);
    expect(load({})).toMatchObject({ ok: true });
  });
});

describe('skills', () => {
  const skills = (value: unknown) => ({ skills: value });
  const solve = { ship: 'ship', review: { review: 'code-review', publish: 'code-post' }, fix: 'code-resolve' };

  test('the defaults are Solve\'s and reach the JSON schema as optional', () => {
    expect(load({})).toMatchObject({ ok: true, config: { skills: solve } });
    expect(defaults.skills).toEqual(solve);
    const schema = userConfigJsonSchema();
    expect(schema.required).not.toContain('skills');
    expect(schema.properties?.skills?.required ?? []).toEqual([]);
  });

  test('the global block takes some keys and keeps the default of the rest, `publish` a name or null', () => {
    expect(load(skills({ ship: 'solve:ship', review: { publish: null } }))).toMatchObject({
      ok: true,
      config: { skills: { ship: 'solve:ship', review: { review: 'code-review', publish: null }, fix: 'code-resolve' } },
    });
  });

  test('a repo takes skills, and omitted keys stay out of it to be inherited', () => {
    const repos = [{ name: 'AshuLab/carrier', skills: { review: { review: 'my-review', publish: null } } }];
    expect(load({ repos })).toMatchObject({ ok: true, config: { repos } });
  });

  test.each([
    ['', 'the empty string'], ['   ', 'blanks'], ['/ship', 'a leading /'], ['$ship', 'a leading $'], ['a/b', 'a path'], ['../ship', 'a relative path'],
    ['ship\nfix', 'a newline'], ['ship;ls', 'a semicolon'], ['shíp', 'a non-ASCII letter'], ['a'.repeat(65), '65 characters'], [42, 'a number'],
  ])('a skill name with %j (%s) is refused naming the key, at every level', (name, _why) => {
    for (const user of [
      skills({ ship: name }),
      skills({ review: { review: name } }),
      skills({ review: { publish: name } }),
      skills({ fix: name }),
      { repos: [{ name: 'AshuLab/carrier', skills: { fix: name } }] },
      { agents: { ...valid.agents, author: { ...valid.agents.author, skills: { ship: name } } } },
      { agents: { ...valid.agents, reviewer: { ...valid.agents.reviewer, skills: { review: { review: name } } } } },
    ]) {
      const errors = errorsOf(user);
      expect(errors).toHaveLength(1);
      expect(errors[0]!.path).toMatch(/skills\./);
    }
  });

  test.each([['ship'], ['solve:ship'], ['a'.repeat(64)], ['my_skill.v2-x']])('a skill name %s is taken', (name) => {
    expect(load(skills({ ship: name }))).toMatchObject({ ok: true, config: { skills: { ship: name } } });
  });

  test('an unknown key is refused naming it, in the block, in review, in a repo and in a role', () => {
    const author = valid.agents.author;
    expect(errorsOf(skills({ bogus: 'x' }))[0]).toMatchObject({ path: 'skills', message: expect.stringContaining('"bogus"') });
    expect(errorsOf(skills({ review: { extra: 'x' } }))[0]).toMatchObject({ path: 'skills.review', message: expect.stringContaining('"extra"') });
    expect(errorsOf({ repos: [{ name: 'AshuLab/carrier', skills: { bogus: 'x' } }] })[0]).toMatchObject({ path: 'repos.0.skills', message: expect.stringContaining('"bogus"') });
    expect(errorsOf({ agents: { ...valid.agents, author: { ...author, skills: { lead: { review: 'x' } } } } })[0]).toMatchObject({ path: 'agents.author.skills', message: expect.stringContaining('"lead"') });
  });

  test('a role takes the skills of its stages in the global roles and in a repo, and one it does not run is refused naming the key', () => {
    const [author, reviewer] = [valid.agents.author, valid.agents.reviewer];
    expect(load({ agents: { author: { ...author, skills: { ship: 'ship', fix: 'fix' } }, reviewer: { ...reviewer, skills: { review: { review: 'review' } } } } })).toMatchObject({ ok: true });
    expect(load({ repos: [{ name: 'AshuLab/carrier', agents: { author: { skills: { fix: 'fix' } }, reviewer: { skills: { review: { publish: null } } } } }] })).toMatchObject({ ok: true });
    expect(errorsOf({ agents: { author: { ...author, skills: { review: { review: 'r' } } }, reviewer } })[0]).toMatchObject({ path: 'agents.author.skills', message: expect.stringContaining('"review"') });
    expect(errorsOf({ agents: { author, reviewer: { ...reviewer, skills: { ship: 's' } } } })[0]).toMatchObject({ path: 'agents.reviewer.skills', message: expect.stringContaining('"ship"') });
    expect(errorsOf({ repos: [{ name: 'AshuLab/carrier', agents: { reviewer: { skills: { fix: 'f' } } } }] })[0]).toMatchObject({ path: 'repos.0.agents.reviewer.skills', message: expect.stringContaining('"fix"') });
  });
});

describe('extra reviewers, the lead\'s skills and the new reasons', () => {
  const extra = { type: 'security', name: 'Seguridad API', profile: 'reviewer-bot', provider: 'claude', model: 'm' };
  const full = { ...extra, effort: 'high', persona: { name: 'Skeptic' }, skills: { review: { review: 'my-review', publish: null } }, failover: [{ provider: 'codex', model: 'x' }] };
  /** A map of entries named `one`, `two`... each with its own name. */
  const mapOf = (...entries: object[]) => Object.fromEntries(entries.map((entry, i) => [['one', 'two', 'three', 'four'][i]!, { ...entry, name: `Reviewer ${i + 1}` }]));
  const globally = (extraReviewers: unknown) => ({ agents: { ...valid.agents, extraReviewers } });
  const repoWith = (agents: object) => ({ repos: [{ name: 'AshuLab/carrier', agents }] });
  const path = (user: object) => errorsOf(user)[0]!.path;
  /** The same file as a global map and as a repo's. */
  const both = (extraReviewers: unknown) => [globally(extraReviewers), repoWith({ extraReviewers })] as const;

  test('a map of zero to three entries with the fields of any agent, the review skills and failover loads, globally and in a repo', () => {
    for (const map of [{}, mapOf(extra), mapOf(full, extra, extra)]) {
      expect(load(globally(map))).toMatchObject({ ok: true, config: { agents: { extraReviewers: map } } });
      expect(load(repoWith({ extraReviewers: map }))).toMatchObject({ ok: true, config: { repos: [{ agents: { extraReviewers: map } }] } });
    }
    expect(load({}).ok && (load({}) as { config: { agents: object } }).config.agents).not.toHaveProperty('extraReviewers');
  });

  test('the JSON schema describes the map: slug keys, and entries that require a type and a name', () => {
    const schema = userConfigJsonSchema().properties as unknown as Record<string, { properties: { extraReviewers: { propertyNames: { pattern: string }; additionalProperties: { required: string[] } } } }>;
    const map = schema.agents!.properties.extraReviewers;
    expect(map.propertyNames.pattern).toBe('^[a-z][a-z0-9-]{0,39}$');
    expect(map.additionalProperties.required).toEqual(expect.arrayContaining(['type', 'name', 'profile', 'provider', 'model']));
  });

  test('the map keeps the order of the file', () => {
    const map = { zeta: { ...extra, name: 'Z' }, alfa: { ...extra, name: 'A' }, mid: { ...extra, name: 'M' } };
    const result = load(globally(map));
    expect(result.ok && Object.keys(result.config.agents.extraReviewers!)).toEqual(['zeta', 'alfa', 'mid']);
  });

  test('a fourth entry is refused naming it, globally and in a repo', () => {
    const [global, repo] = both(mapOf(extra, extra, extra, extra));
    expect(errorsOf(global)[0]).toMatchObject({ path: 'agents.extraReviewers.four', message: expect.stringContaining('at most three') });
    expect(errorsOf(repo)[0]).toMatchObject({ path: 'repos.0.agents.extraReviewers.four' });
  });

  test.each([
    ['2a', 'must be a lowercase slug'],
    ['A', 'must be a lowercase slug'],
    ['a_b', 'must be a lowercase slug'],
    ['', 'must be a lowercase slug'],
    [`a${'b'.repeat(40)}`, 'must be a lowercase slug'],
    ['author', 'are the names of roles'],
    ['reviewer', 'are the names of roles'],
    ['lead', 'are the names of roles'],
    ['lead-reviewer', 'are the names of roles'],
  ])('the key "%s" is refused naming the entry, globally and in a repo', (key, reason) => {
    const [global, repo] = both({ [key]: extra });
    expect(errorsOf(global)[0]).toMatchObject({ path: `agents.extraReviewers.${key}`, message: expect.stringContaining(reason) });
    expect(errorsOf(repo)[0]).toMatchObject({ path: `repos.0.agents.extraReviewers.${key}`, message: expect.stringContaining(reason) });
  });

  test('a key of 40 characters and one of a single letter load', () => {
    expect(load(globally({ [`a${'b'.repeat(39)}`]: extra, a: { ...extra, name: 'Other' } })).ok).toBe(true);
  });

  test('a name that repeats another entry\'s, without regard to case, is refused naming the second entry, globally and in a repo', () => {
    const [global, repo] = both({ one: extra, two: { ...extra, name: 'SEGURIDAD api' } });
    expect(errorsOf(global)[0]).toMatchObject({ path: 'agents.extraReviewers.two.name', message: expect.stringContaining('"one"') });
    expect(errorsOf(repo)[0]).toMatchObject({ path: 'repos.0.agents.extraReviewers.two.name' });
  });

  test('two entries of one type are allowed, and a name that another map has is not a clash', () => {
    expect(load(globally({ one: extra, two: { ...extra, name: 'Other' } })).ok).toBe(true);
    expect(load({ ...globally({ one: extra }), repos: [{ name: 'AshuLab/carrier', agents: { extraReviewers: { one: extra } } }] }).ok).toBe(true);
  });

  test.each([
    ['blank', { name: '   ' }, 'Too small'],
    ['empty', { name: '' }, 'Too small'],
    ['longer than 40 characters', { name: 'x'.repeat(41) }, 'Too big'],
    ['with a line break', { name: 'two\nlines' }, 'one line'],
    ['with a trailing line break', { name: 'one line\n' }, 'one line'],
    ['a number', { name: 5 }, 'expected string'],
    ['a list', { name: ['Seguridad'] }, 'expected string'],
    ['null', { name: null }, 'expected string'],
    ['missing', { name: undefined }, 'expected string'],
  ])('a name that is %s is refused naming it, globally and in a repo', (_, change, reason) => {
    const entry = { ...extra, ...change };
    const [global, repo] = both({ one: entry });
    const found = errorsOf(global);
    expect(found).toHaveLength(1);
    expect(found[0]).toMatchObject({ path: 'agents.extraReviewers.one.name' });
    expect(found[0]!.message).toContain(reason);
    expect(path(repo)).toBe('repos.0.agents.extraReviewers.one.name');
  });

  test.each([
    ['missing', undefined],
    ['null', null],
    ['a number', 5],
    ['not a slug', 'Not A Slug'],
    ['starting with a digit', '2fa'],
    ['empty', ''],
    ['of 41 characters', `a${'b'.repeat(40)}`],
  ])('a type that is %s is refused naming it, globally and in a repo', (_, type) => {
    const entry = { ...extra, type };
    const [global, repo] = both({ one: entry });
    expect(errorsOf(global).map((e) => e.path)).toEqual(['agents.extraReviewers.one.type']);
    expect(path(repo)).toBe('repos.0.agents.extraReviewers.one.type');
  });

  test('a type of 40 characters and one with digits and hyphens load', () => {
    expect(load(globally({ one: { ...extra, type: `a${'b'.repeat(39)}` }, two: { ...extra, name: 'Two', type: 'a11y-2' } })).ok).toBe(true);
  });

  test.each([
    ['a list', [extra]],
    ['an empty list', []],
    ['null', null],
    ['a number', 5],
    ['a text', 'one'],
  ])('extraReviewers as %s is refused with the path and the map it needs, globally and in a repo', (_, value) => {
    const [global, repo] = both(value);
    expect(errorsOf(global)[0]).toMatchObject({ path: 'agents.extraReviewers', message: expect.stringContaining('must be a map from a key to a reviewer') });
    expect(errorsOf(repo)[0]).toMatchObject({ path: 'repos.0.agents.extraReviewers', message: expect.stringContaining('"<key>"') });
    if (Array.isArray(value)) expect(errorsOf(global)[0]!.message).toContain('not a list');
  });

  test('the blocks are strict: an unknown key, or a stage the reviewer does not run, is refused naming it', () => {
    const global = (entry: object) => globally({ one: entry });
    expect(errorsOf(global({ ...extra, bogus: 1 }))[0]).toMatchObject({ path: 'agents.extraReviewers.one', message: expect.stringContaining('"bogus"') });
    expect(errorsOf(global({ ...extra, skills: { lead: { review: 'x' } } }))[0]).toMatchObject({ path: 'agents.extraReviewers.one.skills', message: expect.stringContaining('"lead"') });
    expect(errorsOf(global({ ...extra, skills: { ship: 'x' } }))[0]).toMatchObject({ path: 'agents.extraReviewers.one.skills', message: expect.stringContaining('"ship"') });
    expect(errorsOf(global({ ...extra, skills: { review: { review: 'bad name' } } }))[0]).toMatchObject({ path: 'agents.extraReviewers.one.skills.review.review' });
    expect(errorsOf(global({ ...extra, failover: ['codex'] }))[0]).toMatchObject({ path: 'agents.extraReviewers.one.failover.0' });
  });

  test('a repo\'s entry carries type, name, profile, provider and model, because its map replaces the global one', () => {
    for (const field of ['type', 'name', 'profile', 'provider', 'model']) {
      const { [field]: _, ...without } = extra as Record<string, string>;
      expect(errorsOf(repoWith({ extraReviewers: { one: without } })).map((e) => e.path)).toEqual([`repos.0.agents.extraReviewers.one.${field}`]);
    }
  });

  test('a repo\'s map replaces the global one whole, an empty one included, and no key leaves the global one', () => {
    const user = { agents: { ...valid.agents, extraReviewers: mapOf(extra, extra) }, repos: [{ name: 'AshuLab/carrier', agents: { extraReviewers: { mine: { ...extra, model: 'repo' } } } }, { name: 'AshuLab/other', agents: { extraReviewers: {} } }, { name: 'AshuLab/third' }] };
    const result = load(user);
    if (!result.ok) throw new Error(JSON.stringify(result.errors));
    const resolved = result.config.repos.map((repo) => resolveRepoConfig(result.config, repo).agents.extraReviewers?.map((e) => [e.key, e.model]));
    expect(resolved).toEqual([[['mine', 'repo']], undefined, [['one', 'm'], ['two', 'm']]]);
  });

  test('the profile and provider of each are checked as those of the other roles, global and repo, naming the entry by its key', () => {
    expect(errorsOf(globally(mapOf(extra, { ...extra, profile: 'ghost' })))[0]).toMatchObject({ path: 'agents.extraReviewers.two.profile', message: 'profile "ghost" is not declared in profiles' });
    expect(errorsOf(globally(mapOf({ ...extra, provider: 'ghost' })))[0]).toMatchObject({ path: 'agents.extraReviewers.one.provider', message: 'provider "ghost" is not declared in providers' });
    expect(errorsOf(repoWith({ extraReviewers: { mine: { ...extra, profile: 'ghost' } } }))[0]).toMatchObject({ path: 'repos.0.agents.extraReviewers.mine.profile' });
    expect(errorsOf(repoWith({ extraReviewers: { mine: { ...extra, provider: 'ghost' } } }))[0]).toMatchObject({ path: 'repos.0.agents.extraReviewers.mine.provider' });
  });

  test.each([
    ['an undeclared provider', [{ provider: 'ghost' }], 'agents.extraReviewers.mine.failover.0.provider', '"ghost" is not declared in providers'],
    ['a repeated step', [{ provider: 'codex' }, { provider: 'codex' }], 'agents.extraReviewers.mine.failover.1', 'repeats another step'],
    ['the reviewer\'s own provider and model', [{ provider: 'claude', model: 'm' }], 'agents.extraReviewers.mine.failover.0', 'would move nowhere'],
  ])('its failover steps are checked like failover.roles: %s', (_, failover, at, message) => {
    const errors = errorsOf(globally({ mine: { ...extra, failover } }));
    expect(errors.map((e) => e.path)).toEqual([at]);
    expect(errors[0]!.message).toContain(message);
    expect(path(repoWith({ extraReviewers: { mine: { ...extra, failover } } }))).toBe(`repos.0.${at}`);
  });

  test('the lead takes skills with only lead, and skills.lead has the shape of skills.review, globally, in a repo and in the lead\'s role', () => {
    const lead = { profile: 'reviewer-bot', provider: 'claude', model: 'm' };
    expect(load({ skills: { lead: { review: 'my-lead', publish: null } } })).toMatchObject({ ok: true, config: { skills: { lead: { review: 'my-lead', publish: null } } } });
    expect(load({ skills: { lead: { publish: 'post' } } }).ok).toBe(true);
    expect(load({ repos: [{ name: 'AshuLab/carrier', skills: { lead: { review: 'r', publish: null } } }] }).ok).toBe(true);
    expect(load({ agents: { ...valid.agents, leadReviewer: { ...lead, skills: { lead: { review: 'r', publish: 'p' } } } } }).ok).toBe(true);
    expect(load({ agents: { ...valid.agents, leadReviewer: lead }, repos: [{ name: 'AshuLab/carrier', agents: { leadReviewer: { skills: { lead: { publish: null } } } } }] }).ok).toBe(true);
    // the same name rule as the other skills, and a stage the lead does not run
    expect(path({ skills: { lead: { review: 'a b' } } })).toBe('skills.lead.review');
    expect(path({ skills: { lead: { publish: '../x' } } })).toBe('skills.lead.publish');
    expect(errorsOf({ agents: { ...valid.agents, leadReviewer: { ...lead, skills: { review: { review: 'r' } } } } })[0]).toMatchObject({ path: 'agents.leadReviewer.skills', message: expect.stringContaining('"review"') });
    expect(errorsOf({ agents: { ...valid.agents, leadReviewer: { ...lead, skills: { ship: 's' } } } })[0]).toMatchObject({ path: 'agents.leadReviewer.skills', message: expect.stringContaining('"ship"') });
    expect(errorsOf({ agents: { ...valid.agents, leadReviewer: lead }, repos: [{ name: 'AshuLab/carrier', agents: { leadReviewer: { skills: { fix: 'f' } } } }] })[0]).toMatchObject({ path: 'repos.0.agents.leadReviewer.skills', message: expect.stringContaining('"fix"') });
  });

  test('reviewers_failed and lead_limit take a reason label like the other kinds of stop', () => {
    const reasons = { reviewers_failed: 'carrier:reason:reviewers-failed', lead_limit: 'carrier:reason:lead-limit' };
    expect(load({ labels: { reasons } })).toMatchObject({ ok: true, config: { labels: { reasons } } });
    expect(errorsOf({ labels: { reasons: { reviewers_failed: 'carrier:reason:x', lead_limit: 'carrier:reason:x' } } })[0]!.message).toContain('is the same label as');
  });
});

describe('a repo is watched only when it is a project (ADR 0062)', () => {
  let folder: string;
  beforeEach(() => void (folder = mkdtempSync(join(tmpdir(), 'lp-'))));
  afterEach(() => rmSync(folder, { recursive: true, force: true }));
  const loadIn = (user: object) => {
    const projects = readProjectsFile(folder);
    if (!projects.ok) throw new Error('projects.json should be readable');
    return loadWithProviders({ ...valid, ...user }, projectFinder(projects.projects));
  };

  test('a repo with a project whose origin is that repository loads as before', () => {
    addProjects(folder, ['AshuLab/carrier', 'acme/web']);
    expect(loadIn({ repos: [{ name: 'AshuLab/carrier' }, { name: 'acme/web' }] })).toMatchObject({ ok: true, config: { repos: [{ name: 'AshuLab/carrier' }, { name: 'acme/web' }] } });
  });

  test('a repo with no project is refused, saying to add it as a project', () => {
    addProjects(folder, ['AshuLab/carrier']);
    const result = loadIn({ repos: [{ name: 'AshuLab/carrier' }, { name: 'acme/web' }] });
    expect(result).toEqual({ ok: false, errors: [{ path: 'repos.1.name', message: 'acme/web is not a project: add it as a project, then turn on its Carrier switch' }] });
  });

  test('without a projects.json there are no projects, so every entry is refused, and the engine creates nothing', () => {
    expect(loadIn({ repos: [{ name: 'AshuLab/carrier' }, { name: 'acme/web' }] })).toMatchObject({ ok: false, errors: [{ path: 'repos.0.name' }, { path: 'repos.1.name' }] });
    expect(readdirSync(folder)).toEqual([]);
  });

  test('a project whose folder is gone or has no origin is not the repository', () => {
    addProjects(folder, ['AshuLab/carrier', 'acme/web']);
    rmSync(join(folder, 'projects', 'AshuLab'), { recursive: true });
    rmSync(join(folder, 'projects', 'acme', 'web', '.git'), { recursive: true }); // a folder that is not a repository has no origin
    expect(loadIn({ repos: [{ name: 'AshuLab/carrier' }, { name: 'acme/web' }] })).toMatchObject({ ok: false, errors: [{ path: 'repos.0.name' }, { path: 'repos.1.name' }] });
  });

  test('an engine with no repos needs no project', () => {
    expect(loadIn({ repos: [] }).ok).toBe(true);
  });
});
