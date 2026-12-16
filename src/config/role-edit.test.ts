import { mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, describe, expect, test, vi } from 'vitest';
import { ConfigRefused } from './engine-edit.ts';
import { engineConfigPathOf, providersPathOf } from './places.ts';
import { addExtraReviewer, editFailover, editPersona, editRepoRole, editRole, editSkills, removeExtraReviewer, setLeadReviewer, setOrchestratorProfile, setRepoExtraReviewers } from './role-edit.ts';
import { addProjects, validEngineFile, validEngineRepos } from './testing.ts';

// The role writes of `engine.json`: the file after each request (every key it does not touch stays), a refusal with the words the app's checks gave, its code and its key path and kind, and the file as it was.
let folder: string;
let file: string;
beforeEach(() => {
  folder = mkdtempSync(join(tmpdir(), 're-'));
  file = engineConfigPathOf(folder);
  writeFileSync(file, JSON.stringify(validEngineFile, null, 2));
  addProjects(folder, validEngineRepos);
  writeFileSync(join(folder, 'agents.json'), JSON.stringify({ agents: [{ name: 'artanis-agent' }, { name: 'nova' }, { name: 'zeus' }] }));
  vi.stubEnv('AGENT_FORGE_CONFIG', join(folder, 'agents.json'));
});
afterEach(() => {
  vi.unstubAllEnvs();
  rmSync(folder, { recursive: true, force: true });
});
const written = () => JSON.parse(readFileSync(file, 'utf8'));
const withFile = (change: (file: Record<string, any>) => void) => {
  const edited = structuredClone(validEngineFile) as Record<string, any>;
  change(edited);
  writeFileSync(file, JSON.stringify(edited, null, 2));
};
const refusal = (run: () => unknown) => {
  try {
    run();
  } catch (error) {
    if (error instanceof ConfigRefused) return error;
    throw error;
  }
  throw new Error('expected a refusal');
};
/** The refusal as the engine answers it, and the file untouched (and no temporary file left). */
function refused(run: () => unknown) {
  const before = readFileSync(file, 'utf8');
  const error = refusal(run);
  expect(readFileSync(file, 'utf8')).toBe(before);
  expect(readdirSync(folder).filter((name) => name.endsWith('.tmp'))).toEqual([]);
  return [error.message, error.code, error.params];
}

describe('editRole', () => {
  test('applies the changes together, keeps every other key and the order, and answers the role', () => {
    const result = editRole('author', { provider: 'codex', model: ' gpt-5 ', effort: 'high' }, file, folder);
    expect(written()).toEqual({ ...validEngineFile, agents: { ...validEngineFile.agents, author: { profile: 'author-bot', provider: 'codex', model: 'gpt-5', effort: 'high' } } });
    expect(Object.keys(written())).toEqual(Object.keys(validEngineFile));
    expect(result.saved.agents).toEqual({ author: { profile: 'author-bot', provider: 'codex', model: 'gpt-5', effort: 'high' } });
    editRole('author', { effort: null }, file, folder);
    expect(written().agents.author).toEqual({ profile: 'author-bot', provider: 'codex', model: 'gpt-5' });
  });

  test('a bot or the gh login reuses the profile that already means it, and otherwise gets a free name', () => {
    editRole('reviewer', { identity: { kind: 'forge', agent: 'artanis-agent' } }, file, folder);
    expect(written().agents.reviewer.profile).toBe('author-bot');
    editRole('author', { identity: { kind: 'gh' } }, file, folder);
    expect(written().agents.author.profile).toBe('reviewer-bot');
    withFile((edited) => (edited.profiles.nova = { kind: 'gh' }));
    editRole('author', { identity: { kind: 'forge', agent: 'nova' } }, file, folder);
    expect(written().profiles['nova-2']).toEqual({ kind: 'forge', agent: 'nova' });
    expect(written().agents.author.profile).toBe('nova-2');
    withFile((edited) => ((edited.profiles = { 'my-gh': { kind: 'forge', agent: 'zeus' }, gh: { kind: 'forge', agent: 'zeus' } }), (edited.orchestratorProfile = 'gh'), (edited.agents.author.profile = 'gh'), (edited.agents.reviewer.profile = 'gh')));
    editRole('author', { identity: { kind: 'gh' } }, file, folder);
    expect(written().profiles['gh-2']).toEqual({ kind: 'gh' });
  });

  test('a role that now runs on the provider and model of a failover step drops it, an emptied list goes and failover with it', () => {
    withFile((edited) => (edited.failover = { triggers: ['usage_limit'], roles: { author: [{ provider: 'codex', model: 'g' }, { provider: 'agy', model: 'x' }], reviewer: [{ provider: 'agy', model: 'x' }] } }));
    editRole('author', { provider: 'codex', model: 'g' }, file, folder);
    expect(written().failover.roles).toEqual({ author: [{ provider: 'agy', model: 'x' }], reviewer: [{ provider: 'agy', model: 'x' }] });
    editRole('author', { provider: 'agy', model: 'x' }, file, folder);
    expect(written().failover.roles).toEqual({ reviewer: [{ provider: 'agy', model: 'x' }] });
    editRole('reviewer', { provider: 'agy', model: 'x' }, file, folder);
    expect(written().failover).toEqual({ triggers: ['usage_limit'] });
    withFile((edited) => (edited.failover = { roles: { reviewer: [{ provider: 'agy', model: 'x' }] } }));
    editRole('reviewer', { provider: 'agy', model: 'x' }, file, folder);
    expect('failover' in written()).toBe(false);
  });

  test.each([
    ['a role with no entry', 'leadReviewer', { model: 'm' }, 'Lead reviewer has no entry in engine.json. Add it there first.', 'agents.leadReviewer', 'noEntry'],
  ] as const)('%s is refused with its words, a code and its key path and kind, nothing written', (_what, role, changes, words, path, kind) => {
    expect(refused(() => editRole(role, changes as never, file, folder))).toEqual([words, 'config.problem', { path, problem: kind }]);
  });
});

describe('setLeadReviewer', () => {
  test('an incomplete draft is refused before the file is read', () => {
    rmSync(file);
    expect(refusal(() => setLeadReviewer({ provider: 'codex' }, file, folder))).toMatchObject({ message: 'The lead reviewer needs an identity, a model.', code: 'config.problem', params: { path: 'agents.leadReviewer', problem: 'incomplete' } });
    expect(refusal(() => setLeadReviewer({ model: ' ' }, file, folder)).message).toBe('The lead reviewer needs an identity, a provider, a model.');
  });

  test('a complete draft writes the whole role in one write', () => {
    setLeadReviewer({ identity: { kind: 'forge', agent: 'nova' }, provider: 'codex', model: 'm', effort: 'max' }, file, folder);
    expect(written().agents.leadReviewer).toEqual({ profile: 'nova', provider: 'codex', model: 'm', effort: 'max' });
    expect(written().profiles.nova).toEqual({ kind: 'forge', agent: 'nova' });
    expect(refused(() => setLeadReviewer({ identity: { kind: 'forge', agent: 'ghost' }, provider: 'codex', model: 'm' }, file, folder))[2]).toEqual({ path: 'agents.leadReviewer.profile', problem: 'botNotListed' });
  });

  test('off removes agents.leadReviewer and its failover steps and nothing else; a file with neither is not written and still answers saved', () => {
    withFile((edited) => ((edited.agents.leadReviewer = { profile: 'author-bot', provider: 'claude', model: 'm' }), (edited.failover = { triggers: ['usage_limit'], roles: { leadReviewer: [{ provider: 'codex', model: 'g' }], author: [{ provider: 'agy', model: 'x' }] } })));
    expect(setLeadReviewer(null, file, folder)).toEqual({ saved: {} });
    expect(written()).toEqual({ ...validEngineFile, failover: { triggers: ['usage_limit'], roles: { author: [{ provider: 'agy', model: 'x' }] } } });
    writeFileSync(file, '{"repos":[ ] }');
    expect(setLeadReviewer(null, file, folder)).toEqual({ saved: {} });
    expect(readFileSync(file, 'utf8')).toBe('{"repos":[ ] }');
  });
});

describe('addExtraReviewer', () => {
  const draft = { name: 'Seguridad API', type: 'security', identity: { kind: 'gh' }, provider: 'claude', model: 'opus' } as const;
  const extras = (...names: string[]) => withFile((edited) => (edited.agents.extraReviewers = Object.fromEntries(names.map((name, i) => [`k${i}`, { type: 'general', name, profile: 'author-bot', provider: 'claude', model: 'm' }]))));

  test.each([
    ['no name', { name: undefined }, 'An extra reviewer needs name.', 'name', 'incomplete'],
    ['no type', { type: undefined }, 'An extra reviewer needs type.', 'type', 'incomplete'],
    ['no provider', { provider: undefined }, 'An extra reviewer needs provider.', 'provider', 'incomplete'],
    ['no model', { model: undefined }, 'An extra reviewer needs model.', 'model', 'incomplete'],
    ['an effort the engine does not know', { effort: 'ultra' }, 'Effort must be one of low, medium, high, xhigh, max.', 'effort', 'notOneOf'],
    ['a provider that is not an account', { provider: 'nope' }, 'Provider “nope” is not an account of providers.json. Pick another one.', 'provider', 'notAnAccount'],
  ] as const)('%s is refused naming the field, and the file stays', (_what, change, words, field, kind) => {
    expect(refused(() => addExtraReviewer({ ...draft, ...change } as never, file, folder))).toEqual([words, 'config.problem', { path: `agents.extraReviewers.${field}`, problem: kind }]);
  });

  test('a map that already has three reviewers is refused', () => {
    extras('A', 'B', 'C');
    expect(refused(() => addExtraReviewer(draft, file, folder))[2]).toEqual({ path: 'agents.extraReviewers', problem: 'full' });
  });

  test('a list in the file is refused and not overwritten', () => {
    withFile((edited) => (edited.agents.extraReviewers = []));
    expect(refused(() => addExtraReviewer(draft, file, folder))[2]).toEqual({ path: 'agents.extraReviewers', problem: 'notAMap' });
  });
});

describe('editRepoRole', () => {
  test('removes the entry when nothing is left, and agents when it was the last; fields null removes the whole override', () => {
    editRepoRole('acme/web', 'author', { model: '  ' }, file, folder);
    expect(written().repos[1]).toEqual({ name: 'acme/web' });
    editRepoRole('acme/web', 'reviewer', { model: 'a' }, file, folder);
    editRepoRole('acme/web', 'author', { model: 'b' }, file, folder);
    editRepoRole('acme/web', 'reviewer', null, file, folder);
    expect(written().repos[1].agents).toEqual({ author: { model: 'b' } });
    editRepoRole('acme/web', 'author', null, file, folder);
    expect(written().repos[1]).toEqual({ name: 'acme/web' });
  });

  test.each([
    ['a persona name of 41 characters', { persona: { name: 'x'.repeat(41) } }, 'The persona’s name is one line of up to 40 characters.', 'repos[1].agents.reviewer.persona.name', 'tooLong'],
  ])('%s is refused with its words, code and key path', (_what, fields, words, path, kind) => {
    expect(refused(() => editRepoRole('acme/web', 'reviewer', fields, file, folder))).toEqual([words, 'config.problem', { path, problem: kind }]);
  });

  test('a repo that is no longer in the file is refused', () => {
    expect(refused(() => editRepoRole('x/y', 'reviewer', { model: 'a' }, file, folder))).toEqual(['x/y is no longer in the config file.', 'config.problem', { path: 'repos', problem: 'notWatched' }]);
  });
});

describe('editPersona', () => {
  test.each([
    ['a blank name', ' ', null, 'The persona’s name cannot be empty. Leave it out instead.', 'agents.author.persona.name', 'empty'],
    ['a prompt over 4000 characters', null, 'x'.repeat(4001), 'The persona’s prompt is up to 4000 characters.', 'agents.author.persona.prompt', 'tooLong'],
  ])('%s is refused', (_what, name, prompt, words, path, kind) => {
    expect(refused(() => editPersona('author', name, prompt, file, folder))).toEqual([words, 'config.problem', { path, problem: kind }]);
  });

  test('a role with no entry is refused', () => {
    expect(refused(() => editPersona('leadReviewer', 'a', null, file, folder))[2]).toEqual({ path: 'agents.leadReviewer', problem: 'noEntry' });
  });
});

describe('editSkills', () => {
  const sec = { type: 'security', name: 'Sec', profile: 'reviewer-bot', provider: 'claude', model: 'opus' };
  const lead = { profile: 'reviewer-bot', provider: 'claude', model: 'opus' };
  const edit = (change: (file: Record<string, any>) => void) => withFile((edited) => {
    edited.agents.leadReviewer = lead;
    edited.agents.extraReviewers = { sec };
    change(edited);
  });
  beforeEach(() => edit(() => {}));
  const agents = () => written().agents;

  test.each([
    ['author', 'author', { ship: 'my-ship', fix: 'my-fix' }, ['author'], { ship: 'my-ship', fix: 'my-fix' }],
  ] as const)('the %s gets its own skills at the place of its role, and no other key of the file changes', (_name, target, skills, path, expected) => {
    const before = written();
    const result = editSkills(target, skills, file, folder);
    const after = written();
    const entry = path.reduce((at: any, key) => at[key], after.agents);
    expect(entry.skills).toEqual(expected);
    expect(path.reduce((at: any, key) => at[key], result.saved.agents)).toEqual(entry);
    delete entry.skills;
    expect(after).toEqual(before);
    expect(Object.keys(after)).toEqual(Object.keys(before));
  });

  test('a stage left out is untouched, and the role\'s other keys stay', () => {
    editSkills('reviewer', { review: 'my-review' }, file, folder);
    editSkills('reviewer', { publish: 'my-post' }, file, folder);
    expect(agents().reviewer).toEqual({ ...validEngineFile.agents.reviewer, skills: { review: { review: 'my-review', publish: 'my-post' } } });
    editSkills('reviewer', {}, file, folder);
    expect(agents().reviewer.skills).toEqual({ review: { review: 'my-review', publish: 'my-post' } });
  });

  test('a refusal names the stage of the author and of an extra reviewer too', () => {
    expect(refused(() => editSkills('author', { fix: 'a b' }, file, folder))[2]).toEqual({ path: 'agents.author.skills.fix', problem: 'invalid' });
    expect(refused(() => editSkills({ extraReviewer: 'sec' }, { publish: '/' }, file, folder))[2]).toEqual({ path: 'agents.extraReviewers.sec.skills.review.publish', problem: 'invalid' });
    expect(refused(() => editSkills('leadReviewer', { review: '//x' }, file, folder))[2]).toEqual({ path: 'agents.leadReviewer.skills.lead.review', problem: 'invalid' });
  });

  test('an empty value, blanks or null clear the stage, and an entry or a skills object left empty goes out of the file', () => {
    editSkills('author', { ship: 'my-ship', fix: 'my-fix' }, file, folder);
    editSkills('author', { ship: '', fix: null }, file, folder);
    expect(agents().author).toEqual(validEngineFile.agents.author);
    editSkills('leadReviewer', { review: 'a', publish: 'b' }, file, folder);
    editSkills('leadReviewer', { review: '   ', publish: null }, file, folder);
    expect(agents().leadReviewer).toEqual(lead);
    editSkills({ extraReviewer: 'sec' }, { review: 'a' }, file, folder);
    editSkills({ extraReviewer: 'sec' }, { review: '   ' }, file, folder);
    expect(agents().extraReviewers.sec).toEqual(sec);
  });

  test('none on a publish stage writes null; on any other stage it is refused', () => {
    editSkills('reviewer', { publish: 'none' }, file, folder);
    expect(agents().reviewer.skills).toEqual({ review: { publish: null } });
    editSkills({ extraReviewer: 'sec' }, { publish: ' none ' }, file, folder);
    expect(agents().extraReviewers.sec.skills).toEqual({ review: { publish: null } });
    editSkills('reviewer', { publish: null }, file, folder);
    expect(agents().reviewer.skills).toBeUndefined();
    expect(refused(() => editSkills('reviewer', { review: 'none' }, file, folder))).toEqual(['Only publish can be none: review has to name a skill, or be left empty.', 'config.problem', { path: 'agents.reviewer.skills.review', problem: 'noneNotAllowed' }]);
    expect(refused(() => editSkills('author', { ship: 'none' }, file, folder))[2]).toEqual({ path: 'agents.author.skills.ship', problem: 'noneNotAllowed' });
  });

  test('a stage the role does not run, a lead the file does not have and an extra reviewer that does not exist are refused naming what was wrong', () => {
    expect(refused(() => editSkills('author', { review: 'x' }, file, folder))).toEqual(['Author does not run review: it runs ship and fix.', 'config.problem', { path: 'agents.author.skills.review', problem: 'notRun' }]);
    expect(refused(() => editSkills('reviewer', { ship: 'x' }, file, folder))[2]).toEqual({ path: 'agents.reviewer.skills.ship', problem: 'notRun' });
    expect(refused(() => editSkills({ extraReviewer: 'sec' }, { fix: 'x' }, file, folder))[0]).toBe('An extra reviewer does not run fix: it runs review and publish.');
    expect(refused(() => editSkills({ extraReviewer: 'ghost' }, { review: 'x' }, file, folder))).toEqual(['There is no extra reviewer “ghost” in engine.json.', 'config.problem', { path: 'agents.extraReviewers.ghost', problem: 'noEntry' }]);
    expect(refused(() => editSkills({ extraReviewer: 'toString' }, { review: 'x' }, file, folder))[2]).toEqual({ path: 'agents.extraReviewers.toString', problem: 'noEntry' });
    withFile(() => {});
    expect(refused(() => editSkills('leadReviewer', { review: 'x' }, file, folder))).toEqual(['Lead reviewer has no entry in engine.json. Add it there first.', 'config.problem', { path: 'agents.leadReviewer', problem: 'noEntry' }]);
  });

  test('a file that would not load once changed is refused as it was', () => {
    writeFileSync(join(folder, 'providers.json'), '{');
    expect(refused(() => editSkills('author', { ship: 'x' }, file, folder))[2]).toMatchObject({ path: '(providers.json)' });
  });
});

describe('editFailover', () => {
  test('sets the first two steps, trimmed, keeps the steps after them, and both null removes the list and failover with it', () => {
    withFile((edited) => (edited.failover = { triggers: ['usage_limit'], roles: { author: [{ provider: 'codex' }, { provider: 'agy', model: 'x' }, { provider: 'claude', model: 'kept' }] } }));
    editFailover('author', { provider: 'claude', model: ' haiku ', effort: 'low' }, { provider: 'codex' }, file, folder);
    expect(written().failover.roles.author).toEqual([{ provider: 'claude', model: 'haiku', effort: 'low' }, { provider: 'codex' }, { provider: 'claude', model: 'kept' }]);
    editFailover('author', null, null, file, folder);
    expect(written().failover).toEqual({ triggers: ['usage_limit'] });
    withFile((edited) => (edited.failover = { roles: { author: [{ provider: 'codex' }] } }));
    editFailover('author', null, null, file, folder);
    expect('failover' in written()).toBe(false);
  });

  test.each([
    ['a second provider that is not an account', { provider: 'codex' }, { provider: 'nope' }, 'Then: “nope” is not an account of providers.json. Pick another one.', 'failover.roles.author.1', 'providerNotDeclared'],
    ['a step equal to the role own provider and model', { provider: 'claude', model: 'm' }, null, 'First is the role’s own provider and model, so it would move nowhere.', 'failover.roles.author.0', 'stepOwnRole'],
  ])('%s is refused with its words, code, key path and kind', (_what, first, second, words, path, kind) => {
    expect(refused(() => editFailover('author', first, second, file, folder))).toEqual([words, 'config.problem', { path, problem: kind }]);
  });

  test('a role with no entry is refused, and a step that repeats one kept after the first two too', () => {
    expect(refused(() => editFailover('leadReviewer', { provider: 'codex' }, null, file, folder))[2]).toEqual({ path: 'agents.leadReviewer', problem: 'noEntry' });
    withFile((edited) => (edited.failover = { roles: { author: [{ provider: 'codex' }, { provider: 'agy' }, { provider: 'claude', model: 'k' }] } }));
    expect(refused(() => editFailover('author', { provider: 'claude', model: 'k' }, { provider: 'agy' }, file, folder))[0]).toBe('Step 3 repeats another step of the list.');
  });

  test('the accounts are the ones of providers.json', () => {
    writeFileSync(providersPathOf(folder), JSON.stringify({ providers: { claude: { harness: 'claude' }, codex: { harness: 'codex' }, work: { harness: 'claude' } } }));
    editFailover('author', { provider: 'work' }, null, file, folder);
    expect(written().failover.roles.author).toEqual([{ provider: 'work' }]);
    expect(refused(() => editFailover('author', { provider: 'agy' }, null, file, folder))[2]).toEqual({ path: 'failover.roles.author.0', problem: 'providerNotDeclared' });
  });
});

describe('an extra reviewer as the target of editRole, editPersona and editFailover', () => {
  const target = { extraReviewer: 'seguridad-api' };
  const seguridad = { type: 'security', name: 'Seguridad API', profile: 'author-bot', provider: 'claude', model: 'sonnet', effort: 'high', persona: { name: 'Sentinel', prompt: 'Look for flaws.' }, skills: { review: { review: 'code-review' } }, failover: [{ provider: 'codex', model: 'gpt-5' }, { provider: 'agy', model: 'x' }] };
  const usabilidad = { type: 'ux', name: 'Usabilidad', profile: 'reviewer-bot', provider: 'claude', model: 'opus' };
  beforeEach(() => withFile((edited) => (edited.agents.extraReviewers = { 'seguridad-api': seguridad, usabilidad })));
  const entry = () => written().agents.extraReviewers['seguridad-api'];

  describe('editRole', () => {
    test('changes only what it names, in one write, keeps the key, the place and every other field, and answers the entry and the profiles', () => {
      const result = editRole(target, { identity: { kind: 'forge', agent: 'nova' }, provider: 'agy', model: ' gemini ', effort: null }, file, folder);
      const { effort: _, ...rest } = seguridad;
      expect(entry()).toEqual({ ...rest, profile: 'nova', provider: 'agy', model: 'gemini' });
      expect(Object.keys(written().agents.extraReviewers)).toEqual(['seguridad-api', 'usabilidad']);
      expect(written().agents.extraReviewers.usabilidad).toEqual(usabilidad);
      expect(written().profiles.nova).toEqual({ kind: 'forge', agent: 'nova' });
      expect(result).toEqual({ saved: { agents: { extraReviewers: { 'seguridad-api': entry() } }, profiles: written().profiles } });
      expect(written().agents.author).toEqual(validEngineFile.agents.author);
    });

    test('a provider and model that one of its own failover steps names drops that step, and an emptied list goes', () => {
      editRole(target, { provider: 'codex', model: 'gpt-5' }, file, folder);
      expect(entry().failover).toEqual([{ provider: 'agy', model: 'x' }]);
      editRole(target, { provider: 'agy', model: 'x' }, file, folder);
      expect('failover' in entry()).toBe(false);
      expect(written().failover).toEqual(validEngineFile.failover);
    });

    test.each([
      ['a blank name', { name: '  ' }, 'The name cannot be empty.', 'name', 'empty'],
      ['another reviewer’s name, whatever its case', { name: 'USABILIDAD' }, '“USABILIDAD” is already another reviewer’s name. Pick another one.', 'name', 'taken'],
      ['a type that is not a slug', { type: 'Not A Slug' }, expect.stringContaining('The type is a slug'), 'type', 'notASlug'],
      ['a bot the registry does not list', { identity: { kind: 'forge', agent: 'ghost' } }, '“ghost” is not in Agent Forge’s list. Pick another one.', 'profile', 'botNotListed'],
      ['an empty model', { model: ' ' }, 'The model cannot be empty.', 'model', 'empty'],
    ] as const)('%s is refused naming the field, nothing written', (_what, changes, words, field, kind) => {
      expect(refused(() => editRole(target, changes as never, file, folder))).toEqual([words, 'config.problem', { path: `agents.extraReviewers.seguridad-api.${field}`, problem: kind }]);
    });

    test('name and type are refused for the author, the reviewer and the lead', () => {
      withFile((edited) => (edited.agents.leadReviewer = { profile: 'author-bot', provider: 'claude', model: 'm' }));
      for (const role of ['author', 'reviewer', 'leadReviewer'] as const) {
        expect(refused(() => editRole(role, { name: 'X' }, file, folder))[2]).toEqual({ path: `agents.${role}.name`, problem: 'notAnExtraReviewer' });
        expect(refused(() => editRole(role, { type: 'x' }, file, folder))[2]).toEqual({ path: `agents.${role}.type`, problem: 'notAnExtraReviewer' });
      }
    });

    test.each(['ghost', ])('a key the file does not hold (%s) is refused naming it', (key) => {
      expect(refused(() => editRole({ extraReviewer: key }, { model: 'm' }, file, folder))).toEqual([`There is no extra reviewer “${key}” in engine.json.`, 'config.problem', { path: `agents.extraReviewers.${key}`, problem: 'noEntry' }]);
    });
  });

  describe('editPersona', () => {
    test('writes the persona of the entry, either text alone or both, and takes it out with both null', () => {
      const result = editPersona(target, ' Ada ', null, file, folder);
      expect(entry()).toEqual({ ...seguridad, persona: { name: 'Ada' } });
      expect(result).toEqual({ saved: { agents: { extraReviewers: { 'seguridad-api': entry() } } } });
      editPersona(target, null, 'Check the API.', file, folder);
      expect(entry().persona).toEqual({ prompt: 'Check the API.' });
      editPersona(target, null, null, file, folder);
      expect('persona' in entry()).toBe(false);
      expect(entry()).toEqual({ ...seguridad, persona: undefined });
      expect(written().agents.extraReviewers.usabilidad).toEqual(usabilidad);
    });
  });

  describe('editFailover', () => {
    test('writes the first two steps into the entry own failover, keeps the steps after them, and leaves the global failover alone', () => {
      withFile((edited) => (edited.agents.extraReviewers = { 'seguridad-api': { ...seguridad, failover: [...seguridad.failover, { provider: 'claude', model: 'haiku' }] }, usabilidad }));
      const result = editFailover(target, { provider: 'agy', model: 'y', effort: 'low' }, { provider: 'codex', model: 'gpt-6' }, file, folder);
      expect(entry().failover).toEqual([{ provider: 'agy', model: 'y', effort: 'low' }, { provider: 'codex', model: 'gpt-6' }, { provider: 'claude', model: 'haiku' }]);
      expect(result).toEqual({ saved: { agents: { extraReviewers: { 'seguridad-api': entry() } } } });
      expect(written().failover).toEqual(validEngineFile.failover);
      expect(written().agents.extraReviewers.usabilidad).toEqual(usabilidad);
    });

    test('a first step alone writes one step; both null remove failover, and the reviewer goes back to the Reviewer’s steps', () => {
      editFailover(target, { provider: 'agy' }, null, file, folder);
      expect(entry().failover).toEqual([{ provider: 'agy' }]);
      editFailover(target, null, null, file, folder);
      expect('failover' in entry()).toBe(false);
      expect(entry()).toEqual({ ...seguridad, failover: undefined });
    });

    test.each([
      ['a repeated step', [{ provider: 'agy', model: 'x' }, { provider: 'agy', model: 'x' }], 'Then repeats another step of the list.', 1, 'stepRepeated'],
      ['a step that is the reviewer’s own provider and model', [{ provider: 'claude', model: 'sonnet' }, null], 'First is the reviewer’s own provider and model, so it would move nowhere.', 0, 'stepOwnRole'],
      ['a second step with no first', [null, { provider: 'agy' }], 'Then needs a First step.', 1, 'firstMissing'],
    ] as const)('%s is refused, nothing written', (_what, [first, second], words, index, kind) => {
      expect(refused(() => editFailover(target, first, second, file, folder))).toEqual([words, 'config.problem', { path: `agents.extraReviewers.seguridad-api.failover.${index}`, problem: kind }]);
    });
  });
});

describe('removeExtraReviewer', () => {
  const reviewer = (name: string, profile: string) => ({ type: 'general', name, profile, provider: 'claude', model: 'm', failover: [{ provider: 'codex', model: 'g' }] });
  const three = { a: reviewer('A', 'nova'), b: reviewer('B', 'author-bot'), c: reviewer('C', 'reviewer-bot') };
  const extras = (map: object) => withFile((edited) => ((edited.agents.extraReviewers = map), (edited.profiles = { ...edited.profiles, nova: { kind: 'forge', agent: 'nova' } })));

  test('the middle reviewer goes with its steps, the others keep their keys and their order, the profile and every other key stay', () => {
    extras(three);
    const before = written();
    expect(removeExtraReviewer('b', file, folder)).toEqual({ saved: {} });
    expect(written()).toEqual({ ...before, agents: { ...before.agents, extraReviewers: { a: three.a, c: three.c } } });
    expect(Object.keys(written().agents.extraReviewers)).toEqual(['a', 'c']);
    expect(Object.keys(written())).toEqual(Object.keys(before));
    removeExtraReviewer('a', file, folder);
    expect(written().profiles).toEqual(before.profiles);
  });

  test('the last one takes extraReviewers out of agents, and the file reads as one with no extra reviewer', () => {
    extras({ a: three.a });
    removeExtraReviewer('a', file, folder);
    expect(written().agents).toEqual(validEngineFile.agents);
    expect(written().profiles.nova).toEqual({ kind: 'forge', agent: 'nova' });
  });
});

describe('setRepoExtraReviewers', () => {
  const entry = (name: string, extra: object = {}) => ({ type: 'general', name, profile: 'author-bot', provider: 'claude', model: 'm', ...extra });
  const own = { sec: entry('Sec', { effort: 'high' }), ux: entry('UX') };
  const set = (reviewers: Parameters<typeof setRepoExtraReviewers>[1]) => setRepoExtraReviewers('acme/web', reviewers, file, folder);

  test('a map keeps nothing of the earlier one: an entry is what was sent', () => {
    withFile((edited) => (edited.repos[1].agents.extraReviewers = { sec: { ...own.sec, persona: { name: 'Old' }, failover: [{ provider: 'codex' }] }, gone: entry('Gone') }));
    set({ sec: entry('Sec') });
    expect(written().repos[1].agents.extraReviewers).toEqual({ sec: entry('Sec') });
  });

  test('{} is none: the key stays as an empty map, and null takes it out', () => {
    set({});
    expect(written().repos[1].agents).toEqual({ author: { model: 'opus' }, extraReviewers: {} });
    set(null);
    expect(written()).toEqual(validEngineFile);
  });

  test('taking the key out of the only key of agents takes agents out, and a repo with no key is left as it was', () => {
    withFile((edited) => (edited.repos[1].agents = { extraReviewers: own }));
    set(null);
    expect(written().repos[1]).toEqual({ name: 'acme/web' });
    expect(set(null)).toEqual({ saved: { repos: [{ name: 'acme/web' }] } });
  });

  test.each([
    ['a fourth entry', { a: entry('A'), b: entry('B'), c: entry('C'), d: entry('D') }, 'At most 3 extra reviewers.', 'repos[1].agents.extraReviewers', 'full'],
    ['a key that is not a slug', { 'Sec API': entry('Sec') }, expect.stringContaining('The key “Sec API”'), 'repos[1].agents.extraReviewers.Sec API', 'badKey'],
    ['a missing profile', { sec: { ...entry('Sec'), profile: undefined } }, 'An extra reviewer needs profile.', 'repos[1].agents.extraReviewers.sec.profile', 'incomplete'],
    ['a name of 41 characters', { sec: entry('x'.repeat(41)) }, 'The name is one line of up to 40 characters.', 'repos[1].agents.extraReviewers.sec.name', 'tooLong'],
    ['a name another entry has, without regard to case', { sec: entry('Sec'), ux: entry(' sEC ') }, '“sEC” is already another reviewer’s name. Pick another one.', 'repos[1].agents.extraReviewers.ux.name', 'taken'],
    ['a profile the file does not declare', { sec: entry('Sec', { profile: 'ghost' }) }, 'Identity “ghost” is not declared in profiles. Pick another one.', 'repos[1].agents.extraReviewers.sec.profile', 'notDeclared'],
    ['an effort that is not one', { sec: entry('Sec', { effort: 'extreme' }) }, expect.stringContaining('Effort must be one of'), 'repos[1].agents.extraReviewers.sec.effort', 'notOneOf'],
  ])('%s is refused naming the field, and the file is as it was', (_what, reviewers, words, path, kind) => {
    withFile((edited) => (edited.repos[1].agents.extraReviewers = { old: entry('Old') }));
    expect(refused(() => set(reviewers as never))).toEqual([words, 'config.problem', { path, problem: kind }]);
  });

  test('a repo that is not in the file is refused', () => {
    expect(refused(() => setRepoExtraReviewers('x/y', {}, file, folder))).toEqual(['x/y is no longer in the config file.', 'config.problem', { path: 'repos', problem: 'notWatched' }]);
  });
});

describe('setOrchestratorProfile', () => {
  test('sets the profile and null takes the key out, every other key staying', () => {
    withFile((edited) => delete edited.orchestratorProfile);
    expect(setOrchestratorProfile('author-bot', file, folder)).toEqual({ saved: { orchestratorProfile: 'author-bot' } });
    expect(written().orchestratorProfile).toBe('author-bot');
    expect(setOrchestratorProfile(null, file, folder)).toEqual({ saved: {} });
    expect('orchestratorProfile' in written()).toBe(false);
    expect(written().agents).toEqual(validEngineFile.agents);
  });

  test('a profile the file does not declare is refused by the schema and the file stays', () => {
    const [, code, params] = refused(() => setOrchestratorProfile('ghost', file, folder));
    expect([code, (params as { path: string }).path]).toEqual(['config.problem', 'orchestratorProfile']);
  });
});

test('a file that is not there, not JSON or not an object is refused and not made', () => {
  rmSync(file);
  expect(refusal(() => editRole('author', { model: 'm' }, file, folder)).params).toEqual({ path: '(file)', problem: 'notFound' });
  writeFileSync(file, '[]');
  expect(refusal(() => setOrchestratorProfile('a', file, folder)).params).toEqual({ path: '(file)', problem: 'notAnObject' });
  expect(readFileSync(file, 'utf8')).toBe('[]');
});
