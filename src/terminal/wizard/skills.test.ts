import { join } from 'node:path';
import { expect, test } from 'vitest';
import { defaults, loadConfig } from '../../config/load.ts';
import type { InitFlags } from './flags.ts';
import { asFiles, fakeDeps, providersWritten, quietUi, useTempDir } from './testing.ts';
import { runInit } from './wizard.ts';

// `carrier init` and the skills each role runs, through `runInit` over the fake terminal and a fake `engine.json`.

const dir = useTempDir();
const gate = "Use Solve's skills for every role?";
const notNow = 'Start Carrier now?';
const recap = 'This is what will be saved';

const withHome = async <T>(run: () => Promise<T>) => {
  process.env.CARRIER_HOME = join(dir, 'home');
  try {
    return await run();
  } finally {
    delete process.env.CARRIER_HOME;
  }
};

const base = {
  repos: [{ name: 'X/y' }],
  profiles: { 'tassadar-agent': { kind: 'forge', agent: 'tassadar-agent' }, gh: { kind: 'gh' } },
  orchestratorProfile: 'tassadar-agent',
  providers: { claude: { harness: 'claude' }, codex: { harness: 'codex' } },
  agents: {
    author: { profile: 'tassadar-agent', provider: 'claude', model: 'opus' },
    reviewer: { profile: 'gh', provider: 'codex', model: 'gpt-test' },
  },
};

/** A file that names skills in the author, the reviewer, an extra reviewer and the lead. */
const named = {
  ...base,
  agents: {
    author: { ...base.agents.author, skills: { ship: 'my-ship', fix: 'my-fix' } },
    reviewer: { ...base.agents.reviewer, skills: { review: { review: 'my-review', publish: null } } },
    extraReviewers: { seguridad: { type: 'security', name: 'Seguridad', profile: 'gh', provider: 'claude', model: 'm', skills: { review: { review: 'sec-review' } } } },
    leadReviewer: { profile: 'gh', provider: 'codex', model: 'gpt-test', skills: { lead: { review: 'my-lead' } } },
  },
};

const flagged = async (flags: InitFlags) => {
  const { deps, written } = fakeDeps();
  const out = join(dir, `flags-${Object.keys(flags).join('-')}.json`);
  await runInit({ repo: ['A/b'], yes: true, out, ...flags }, quietUi().ui, deps);
  const config = JSON.parse(written[out]!);
  expect(loadConfig(defaults, config, providersWritten(written) as never).ok).toBe(true); // what is written loads
  return config;
};

test('each skill flag writes the stage of its role at the place of the spec, and the file loads', async () => {
  const config = await flagged({
    authorShipSkill: 'my-ship',
    authorFixSkill: 'my-fix',
    reviewerReviewSkill: 'my-review',
    reviewerPublishSkill: 'my-post',
    leadReviewer: 'codex:gpt-test',
    leadReviewerReviewSkill: 'my-lead',
    leadReviewerPublishSkill: 'my-lead-post',
    extraReviewer: ['Seguridad API=claude:sonnet', 'Usabilidad=claude:sonnet'],
    extraReviewerReviewSkill: ['Seguridad API=sec-review', 'Usabilidad=ux-review'],
    extraReviewerPublishSkill: ['Usabilidad=ux-post'],
  });
  expect(config.agents.author.skills).toEqual({ ship: 'my-ship', fix: 'my-fix' });
  expect(config.agents.reviewer.skills).toEqual({ review: { review: 'my-review', publish: 'my-post' } });
  expect(config.agents.leadReviewer.skills).toEqual({ lead: { review: 'my-lead', publish: 'my-lead-post' } });
  expect(config.agents.extraReviewers['seguridad-api'].skills).toEqual({ review: { review: 'sec-review' } });
  expect(config.agents.extraReviewers.usabilidad.skills).toEqual({ review: { review: 'ux-review', publish: 'ux-post' } });
  expect(config).not.toHaveProperty('skills'); // the global skills stay the file's
});

test('a lead flag with no lead reviewer is refused, under --yes before anything is asked and in a run that asks once the lead is settled; nothing is written', async () => {
  const { deps, written } = fakeDeps();
  await expect(runInit({ repo: ['A/b'], yes: true, out: join(dir, 'nolead.json'), leadReviewerPublishSkill: 'none' }, quietUi().ui, deps)).rejects.toThrow('--lead-reviewer-publish-skill: there is no lead reviewer');
  const asking = quietUi({ 'Add a lead reviewer?': false });
  await expect(runInit({ repo: ['A/b'], out: join(dir, 'nolead2.json'), leadReviewerReviewSkill: 'x' }, asking.ui, deps)).rejects.toThrow('--lead-reviewer-review-skill: there is no lead reviewer');
  expect(written).toEqual({});
});

test('a name the config refuses is asked again naming the rule, and the name that follows is written', async () => {
  const { deps, written } = fakeDeps();
  const { ui, asked } = quietUi({ [gate]: false, 'Author ship skill': ['has space', 'none', '$good-ship'], [notNow]: false });
  const out = join(dir, 'refused.json');
  await runInit({ repo: ['A/b'], out }, ui, deps);
  expect(asked.filter((question) => question === 'Author ship skill')).toHaveLength(3);
  expect(asked.filter((question) => question.startsWith('warn:') && question.endsWith(': try another name'))).toEqual([
    expect.stringContaining('starting with a letter or a digit'),
    'warn:only a publish skill can be none, ship has to name a skill: try another name',
  ]);
  expect(JSON.parse(written[out]!).agents.author.skills).toEqual({ ship: 'good-ship' });
});

test('--yes asks nothing about skills and uses Solve\'s, even over a file that names skills', async () => {
  const { deps, written } = fakeDeps({ exists: () => true, readConfig: asFiles(named) });
  const { ui, asked } = quietUi({ [notNow]: false });
  await withHome(() => runInit({ repo: ['A/b'], yes: true }, ui, deps));
  expect(asked.filter((question) => question === gate || question.endsWith(' skill'))).toEqual([]);
  expect(JSON.stringify(JSON.parse(written[join(dir, 'home', 'engine.json')]!))).not.toContain('my-ship');
});

test('an extra reviewer starts on what the Reviewer ended with, and a skill the file names for it starts on its own', async () => {
  const { deps, written } = fakeDeps();
  const defaultsSeen: Record<string, string[]> = {};
  const answers = quietUi({ [gate]: false, 'Reviewer review skill': 'my-review', 'Add another reviewer?': [true, false], 'What is this extra reviewer called?': 'Seguridad', 'What does it look at? A type, like general, security or ux': 'security', [notNow]: false });
  const out = join(dir, 'like-reviewer.json');
  await runInit({ repo: ['A/b'], out }, { ...answers.ui, text: async (o) => ((defaultsSeen[o.message] ??= []).push(o.defaultValue ?? ''), answers.ui.text(o)) }, deps);
  expect(defaultsSeen['Extra reviewer review skill']).toEqual(['my-review']);
  expect(defaultsSeen['Extra reviewer publish skill']).toEqual(['code-post']);
  const config = JSON.parse(written[out]!);
  expect(config.agents.extraReviewers.seguridad.skills).toEqual({ review: { review: 'my-review' } }); // the extra does not inherit the Reviewer's, so it is written for it
});

test('editing: an extra reviewer already in the file without skills of its own starts on what it takes, not on what the Reviewer ended with', async () => {
  const bare = { ...named, agents: { ...named.agents, extraReviewers: { seguridad: { ...named.agents.extraReviewers.seguridad, skills: undefined } } } };
  const { deps, written } = fakeDeps({ exists: () => true, readConfig: asFiles(bare) });
  const seen: Record<string, unknown> = {};
  const answers = quietUi({ [notNow]: false });
  await withHome(() => runInit({}, { ...answers.ui, text: async (o) => ((seen[o.message] = o.defaultValue), answers.ui.text(o)) }, deps));
  expect(seen).toMatchObject({ 'Reviewer review skill': 'my-review', 'Extra reviewer review skill': 'code-review', 'Extra reviewer publish skill': 'code-post' });
  expect(JSON.parse(written[join(dir, 'home', 'engine.json')]!).agents.extraReviewers.seguridad).not.toHaveProperty('skills'); // Enter wrote nothing for it
});

test('a dash puts a stage back to what the role takes, when the file names a skill for it', async () => {
  const { deps, written } = fakeDeps({ exists: () => true, readConfig: asFiles(named) });
  await withHome(() => runInit({}, quietUi({ [notNow]: false, 'Author ship skill': '-', 'Reviewer review skill': '-' }).ui, deps));
  const config = JSON.parse(written[join(dir, 'home', 'engine.json')]!);
  expect(config.agents.author.skills).toEqual({ fix: 'my-fix' });
  expect(config.agents.reviewer.skills).toEqual({ review: { publish: null } });
});

test('a name equal to what the file\'s global skills name is not written, and Solve\'s own name is when the global one is another', async () => {
  const withGlobal = { ...named, agents: { ...base.agents }, skills: { review: { review: 'team-review' } } };
  const { deps, written } = fakeDeps({ exists: () => true, readConfig: asFiles(withGlobal) });
  await withHome(() => runInit({ reviewerReviewSkill: 'team-review', reviewerPublishSkill: 'code-post', authorShipSkill: 'ship' }, quietUi({ [notNow]: false }).ui, deps));
  const config = JSON.parse(written[join(dir, 'home', 'engine.json')]!);
  expect(config.agents.reviewer).not.toHaveProperty('skills'); // the Reviewer takes team-review anyway
  expect(config.skills).toEqual({ review: { review: 'team-review' } });
  const solves = fakeDeps({ exists: () => true, readConfig: asFiles(withGlobal) });
  await withHome(() => runInit({ reviewerReviewSkill: 'code-review' }, quietUi({ [notNow]: false }).ui, solves.deps));
  expect(JSON.parse(solves.written[join(dir, 'home', 'engine.json')]!).agents.reviewer.skills).toEqual({ review: { review: 'code-review' } });
});

test('the recap lists the skills that were named, each role on its own line, and the "Change an answer" menu can jump to them', async () => {
  const { deps } = fakeDeps({ exists: () => true, readConfig: asFiles(named) });
  const base = quietUi({ [notNow]: false });
  const notes: Record<string, string> = {};
  await withHome(() => runInit({}, { ...base.ui, note: (message, title) => void (notes[title] = message) }, deps));
  const lines = notes[recap]!.split('\n').filter((line) => line.startsWith('Skills') || /^\s+(author|reviewer|Seguridad|lead reviewer):/.test(line));
  expect(lines.map((line) => line.trim().replace(/^Skills\s+/, ''))).toEqual(['author: ship my-ship, fix my-fix', 'reviewer: review my-review, publish none', 'Seguridad: review sec-review', 'lead reviewer: review my-lead']);

  const jump = quietUi({ 'Save it?': ['change', 'save'], 'Which part do you want to change?': 'skills', [gate]: [false], [notNow]: false });
  const { deps: plain } = fakeDeps();
  await runInit({ repo: ['A/b'], out: join(dir, 'jump.json') }, jump.ui, plain);
  expect(jump.asked.filter((question) => question === gate)).toHaveLength(2);
  expect(jump.asked.filter((question) => question === 'Author ship skill')).toHaveLength(2); // asked again by the jump, and nothing else was
  expect(jump.asked.filter((question) => question === 'GitHub profile for the author')).toHaveLength(1);
});
