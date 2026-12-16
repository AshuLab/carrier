import { expect, test } from 'vitest';
import type { InitFlags } from './flags.ts';
import { extraFailoverProblem, failoverProblem, failoverSteps, flagProblem, parseExtras } from './validate-flags.ts';

const ok: InitFlags = { repo: ['A/b'], yes: true };

test('flags with nothing wrong, or none, have no problem', () => {
  expect(flagProblem({})).toBeUndefined();
  expect(flagProblem(ok)).toBeUndefined();
  expect(flagProblem({ ...ok, author: 'claude:sonnet', authorProfile: 'forge:artanis-agent', orchestratorProfile: 'forge:artanis-agent', authorProvider: 'ollama', authorEffort: 'max', authorPersonaName: 'Ada', authorPersonaPrompt: 'Terse.', reviewerProfile: 'gh', leadReviewerEffort: 'low' })).toBeUndefined();
});

test('skill flags the config accepts have no problem: a name, a leading / or $, an empty value, none on a publish and a plugin:skill', () => {
  expect(flagProblem({ ...ok, authorShipSkill: 'my-ship', authorFixSkill: '/solve:code-resolve', reviewerReviewSkill: '$x', reviewerPublishSkill: 'none', leadReviewer: 'codex:m', leadReviewerPublishSkill: '', extraReviewer: ['A=claude:m'], extraReviewerPublishSkill: ['A=none'], extraReviewerReviewSkill: ['A=plugin:skill'] })).toBeUndefined();
  expect(parseExtras({ extraReviewer: ['A=claude:m'], extraReviewerReviewSkill: ['A=x'], extraReviewerPublishSkill: ['A=none'] }).reviewers[0]).toMatchObject({ reviewSkill: 'x', publishSkill: 'none' });
});

test.each([
  ['an empty effort', { reviewerEffort: '' }, '--reviewer-effort ""'],
  ['an unknown harness', { author: 'gemini:x' }, '--author: '],
  ['an orchestrator profile that is neither forge:<agent> nor gh', { orchestratorProfile: 'me' }, '--orchestrator-profile: '],
  ['--yes with no repo', { yes: true }, '--repo'],
] as [string, InitFlags, string][])('%s is refused naming its flag', (_name, flags, expected) => {
  expect(flagProblem(flags)).toContain(expected);
});

test('the first problem found is the one reported', () => {
  expect(flagProblem({ authorEffort: 'turbo', reviewerEffort: 'nope', repo: ['x'], yes: true })).toContain('--author-effort');
  expect(flagProblem({ repo: ['x'], yes: true })).toContain('--repo "x"');
});

test.each([
  ['an account that starts with a digit', '1a', '--author-failover "1a"'],
])('failover: %s is refused, naming the flag', (_name, step, expected) => {
  expect(flagProblem({ ...ok, authorFailover: [step] })).toContain(expected);
  expect(flagProblem({ ...ok, reviewerFailover: ['codex', step] })).toContain('--reviewer-failover');
});

test('failover: a model may hold colons, so claude:llama3:8b is account claude with model llama3:8b', () => {
  const flags: InitFlags = { ...ok, authorFailover: ['claude:llama3:8b', 'codex'] };
  expect(flagProblem(flags)).toBeUndefined();
  expect(failoverSteps(flags, 'author')).toEqual([{ provider: 'claude', model: 'llama3:8b' }, { provider: 'codex' }]);
  expect(failoverSteps(flags, 'reviewer')).toBeUndefined();
});

test('failover: at most two steps and no step twice', () => {
  expect(flagProblem({ ...ok, leadReviewerFailover: ['a', 'b', 'c'] })).toContain('--lead-reviewer-failover: at most 2 steps');
  expect(flagProblem({ ...ok, authorFailover: ['codex:m', 'codex:m'] })).toContain('--author-failover "codex:m": it repeats an earlier step');
  expect(flagProblem({ ...ok, authorFailover: ['codex', 'codex:m'] })).toBeUndefined();
});

test('failover: an account that is not among the known ones is refused naming the flag and the accounts there are', () => {
  const flags: InitFlags = { ...ok, reviewerFailover: ['codex', 'ghost:m'] };
  expect(flagProblem(flags)).toBeUndefined(); // it parses; whether the account exists needs the accounts
  expect(failoverProblem(flags, ['claude', 'codex'], {})).toBe('--reviewer-failover "ghost:m": there is no account named "ghost" (accounts: claude, codex)');
  expect(failoverProblem(flags, ['claude', 'codex', 'ghost'], {})).toBeUndefined();
  expect(failoverProblem({}, [], {})).toBeUndefined();
});

// The flags that name an extra reviewer.

test('--extra-reviewer creates the reviewers in the order given, and each field flag sets that field of the reviewer it names and no other', () => {
  const flags: InitFlags = {
    ...ok,
    extraReviewer: ['Seguridad API=claude:sonnet', 'Usabilidad=codex:gpt-5'],
    extraReviewerType: ['usabilidad=ux'], // a name is compared without regard to case
    extraReviewerProfile: ['Seguridad API=forge:sentinel'],
    extraReviewerEffort: ['Usabilidad=high'],
    extraReviewerProvider: ['Seguridad API=ollama'],
    extraReviewerPersonaName: ['Usabilidad=Ada'],
    extraReviewerPersonaPrompt: ['Usabilidad=Be terse. a=b'],
    extraReviewerFailover: ['Seguridad API=codex:gpt-5', 'Usabilidad=claude', 'Seguridad API=claude'],
  };
  expect(flagProblem(flags)).toBeUndefined();
  expect(parseExtras(flags).reviewers).toEqual([
    { name: 'Seguridad API', agent: 'claude:sonnet', profile: 'forge:sentinel', provider: 'ollama', failover: ['codex:gpt-5', 'claude'] },
    { name: 'Usabilidad', agent: 'codex:gpt-5', type: 'ux', effort: 'high', personaName: 'Ada', personaPrompt: 'Be terse. a=b', failover: ['claude'] },
  ]);
});

test.each([
  ['a field flag with no --extra-reviewer', { extraReviewerEffort: ['A=high'] }, '--extra-reviewer-effort "A=high": no --extra-reviewer'],
  ['a fourth --extra-reviewer', { extraReviewer: ['a=claude:m', 'b=claude:m', 'c=claude:m', 'd=claude:m'] }, '--extra-reviewer: at most 3 extra reviewers, 4 were given'],
  ['a name given twice without regard to case', { extraReviewer: ['Seg=claude:m', 'SEG=codex:m'] }, '--extra-reviewer "SEG=codex:m": another extra reviewer already has that name'],
  ['a name with a line break', { extraReviewer: ['a\nb=claude:m'] }, 'must be one line'],
  ['a value with no =', { extraReviewer: ['claude:m'] }, '--extra-reviewer "claude:m": expected "<name>=<value>"'],
  ['a field value with no =', { extraReviewer: ['A=claude:m'], extraReviewerType: ['ux'] }, '--extra-reviewer-type "ux": expected "<name>=<value>"'],
  ['an agent that is not <harness>:<model>', { extraReviewer: ['A=claude'] }, '--extra-reviewer: '],
  ['a type that is not a slug', { extraReviewer: ['A=claude:m'], extraReviewerType: ['A=Not A Slug'] }, '--extra-reviewer-type "Not A Slug"'],
  ['a type given twice for one reviewer', { extraReviewer: ['A=claude:m'], extraReviewerType: ['A=ux', 'a=ui'] }, '--extra-reviewer-type "a=ui": "A" already has one'],
  ['a profile that is neither forge:<agent> nor gh', { extraReviewer: ['A=claude:m'], extraReviewerProfile: ['A=me'] }, '--extra-reviewer-profile: '],
  ['a malformed failover step', { extraReviewer: ['A=claude:m'], extraReviewerFailover: ['A=codex:'] }, '--extra-reviewer-failover "codex:"'],
] as [string, InitFlags, string][])('extra reviewer flags: %s is refused, naming its flag', (_name, flags, expected) => {
  expect(flagProblem({ ...ok, ...flags })).toContain(expected);
  expect(parseExtras(flags).reviewers).toEqual([]);
});

test('extra reviewer failover: an account that is not known is refused naming the flag, and a step that is the reviewer\'s own account and model', () => {
  const { reviewers } = parseExtras({ extraReviewer: ['A=claude:m', 'B=codex:n'], extraReviewerFailover: ['B=ghost:m'] });
  expect(extraFailoverProblem(reviewers, ['claude', 'codex'], [{ provider: 'claude', model: 'm' }, { provider: 'codex', model: 'n' }])).toBe('--extra-reviewer-failover "ghost:m": there is no account named "ghost" (accounts: claude, codex)');
  expect(extraFailoverProblem(reviewers, ['claude', 'codex', 'ghost'], [{ provider: 'claude', model: 'm' }, { provider: 'codex', model: 'n' }])).toBeUndefined();
  const own = parseExtras({ extraReviewer: ['A=claude:m'], extraReviewerFailover: ['A=claude:m'] }).reviewers;
  expect(extraFailoverProblem(own, ['claude'], [{ provider: 'claude', model: 'm' }])).toContain("that is the extra reviewer A's own account and model");
});
