import { describe, expect, test } from 'vitest';
import { defaultSkills, resolveReviewSkills, resolveSkills, savedSkills, solveSkills } from './skills.ts';

const own = (name: string) => ({ name, named: true });

describe('resolveSkills', () => {
  test('the global wins over Solve\'s defaults and counts as named only when it differs', () => {
    expect(resolveSkills({ triage: 'my-triage', refine: { sharpen: 'sharpen', spec: 'my-spec', tickets: 'to-tickets' }, ship: 'my-ship', review: { review: 'code-review', publish: null }, fix: 'code-resolve' })).toEqual({
      triage: own('my-triage'),
      refine: { sharpen: { name: 'sharpen', named: false }, spec: own('my-spec'), tickets: { name: 'to-tickets', named: false } },
      ship: own('my-ship'),
      review: { review: { name: 'code-review', named: false }, publish: null },
      fix: { name: 'code-resolve', named: false },
    });
  });
});

describe('resolveReviewSkills', () => {
  const global = { ...solveSkills, review: { review: 'g-review', publish: 'g-publish' } };
  const none = { ...solveSkills };

  test('what no level names for the lead comes from the repo\'s skills.review, then the global, then Solve\'s, and a skills.review the person named is named', () => {
    expect(resolveReviewSkills('lead', global, { review: { review: 'r-review' } })).toEqual({ review: own('r-review'), publish: own('g-publish') });
    expect(resolveReviewSkills('lead', global, undefined)).toEqual({ review: own('g-review'), publish: own('g-publish') });
    expect(resolveReviewSkills('lead', { ...none, review: { review: 'code-review', publish: null } }, undefined)).toEqual({ review: { name: 'code-review', named: false }, publish: null });
    expect(resolveReviewSkills('lead', none, { review: { publish: null } }, { review: 'x' })).toEqual({ review: own('x'), publish: null });
  });

  test('an extra reviewer takes its own entry, the repo\'s skills.review, the global and Solve\'s, and ignores skills.lead', () => {
    const withLead = { ...global, lead: { review: 'gl-review' } };
    const repo = { lead: { review: 'rl-review' }, review: { review: 'r-review' } };
    expect(resolveReviewSkills('review', withLead, repo, { publish: null })).toEqual({ review: own('r-review'), publish: null });
    expect(resolveReviewSkills('review', withLead, undefined, { review: 'mine' })).toEqual({ review: own('mine'), publish: own('g-publish') });
    expect(resolveReviewSkills('review', none, undefined)).toEqual(defaultSkills.review);
  });
});

test('an epic saved without skills reads Solve\'s defaults, none named', () => {
  expect(savedSkills(null)).toEqual(defaultSkills);
  expect(savedSkills({})).toEqual(defaultSkills);
  expect(savedSkills({ skills: resolveSkills(solveSkills, { fix: 'x' }) }).fix).toEqual(own('x'));
});
