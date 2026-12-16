import { mkdirSync, readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { stripVTControlCharacters } from 'node:util';
import { expect, test } from 'vitest';
import { defaults, loadConfig } from '../../config/load.ts';
import { Back, Cancelled, type Ui } from '../prompts/types.ts';
import { realDeps } from './deps.ts';
import type { InitFlags } from './flags.ts';
import { asFiles, fakeDeps, fakeMachine, okCheck, providersWritten, quietUi, useTempDir } from './testing.ts';
import { runInit } from './wizard.ts';

const dir = useTempDir();
const notNow = 'Start Carrier now?'; // Enter would start it

const withHome = async <T>(run: () => Promise<T>) => {
  process.env.CARRIER_HOME = join(dir, 'home');
  try {
    return await run();
  } finally {
    delete process.env.CARRIER_HOME;
  }
};

const existingKey = `A config already exists at ${join(dir, 'home', 'engine.json')}`;

const existing = {
  repos: [{ name: 'X/y' }, { name: 'X/z' }],
  profiles: { 'tassadar-agent': { kind: 'forge', agent: 'tassadar-agent' }, gh: { kind: 'gh' } },
  orchestratorProfile: 'tassadar-agent',
  providers: { claude: { harness: 'claude' }, codex: { harness: 'codex' } },
  agents: {
    author: { profile: 'tassadar-agent', provider: 'claude', model: 'opus' },
    reviewer: { profile: 'gh', provider: 'codex', model: 'gpt-test' },
  },
};

test('providers are not asked: what the detector found is shown and written switched off, with the extras asked for, and the recap says where the file goes', async () => {
  const { deps, written } = fakeDeps({ machine: fakeMachine({ version: async (command) => (command.endsWith('claude') ? '2.1.3' : '0.5.0'), login: async (harness) => (harness === 'codex' ? 'out' : 'in'), localModels: async (kind) => (kind === 'ollama' ? ['qwen3:8b'] : Promise.reject(new Error('down'))) }) });
  const { ui, asked, notes } = quietUi({ 'Add another account?': [true, false], 'Which agent CLI runs this account?': 'claude', 'Where does this account run?': 'ollama' });
  const out = join(dir, 'd.json');
  const folder = join(dir, 'carrier-home');
  await runInit({ repo: ['A/b'], out }, ui, deps, folder);
  expect(asked.indexOf('Which agent CLI runs this account?')).toBeGreaterThan(asked.indexOf('Add another account?')); // only the extras are asked, after the gate
  expect(notes.find((n) => n.title === 'Found on this Mac')!.message).toBe(
    ['Claude Code  /opt/bin/claude · 2.1.3 · signed in', 'Codex        /opt/bin/codex · 0.5.0 · signed out', 'Antigravity  not found', 'LM Studio    not running', 'Ollama       running · 1 models'].join('\n'),
  );
  expect(providersWritten(written, folder)).toEqual({ claude: { harness: 'claude' }, codex: { harness: 'codex' }, 'claude-2': { harness: 'claude', provider: 'ollama' } });
  expect(stripVTControlCharacters(notes.find((n) => n.title === 'AI accounts')!.message)).toContain('2 accounts were added for the agent CLIs found on this Mac that had none'); // what was found is said to be already there
  expect(notes.find((n) => n.title === 'This is what will be saved')!.message).toContain(`Accounts file ${join(folder, 'providers.json')}`); // not next to --out
});

test('failed checks are reported in the closing line', async () => {
  const { deps } = fakeDeps({ doctor: async () => [{ name: 'gh installed', status: 'fail' }] });
  const { ui, asked } = quietUi();
  await runInit({ out: join(dir, 'g.json') }, ui, deps);
  expect(asked.at(-1)).toContain('1 check failed');
  expect(asked.at(-1)).toContain('carrier doctor --config');
});

test('the recap lists what will be saved, and declining it writes nothing', async () => {
  const { deps, written } = fakeDeps();
  const notes: Record<string, string> = {};
  const { ui } = quietUi({ 'Save it?': 'cancel' });
  const spy: Ui = { ...ui, note: (m, title) => void (notes[title] = m) };
  await expect(runInit({ repo: ['A/b'], out: join(dir, 'u.json') }, spy, deps)).rejects.toBeInstanceOf(Cancelled);
  expect(written).toEqual({});
  expect(notes['This is what will be saved']).toMatch(/Repos {9}A\/b\nOrchestrator {2}artanis-agent\nAccounts {6}claude, codex\nAuthor {8}artanis-agent · claude \(Claude Code\) · sonnet · high\nReviewer {6}tassadar-agent · codex \(Codex\) · gpt-test · high\nConfig {8}/);
});

test('--yes prints the recap of what it chose, before the checks run', async () => {
  const order: string[] = [];
  const { deps } = fakeDeps({ doctor: async () => (order.push('checks'), [okCheck]) });
  const { ui } = quietUi();
  const out = join(dir, 'yes-recap.json');
  await runInit({ repo: ['A/b'], out, yes: true }, { ...ui, note: (m, title) => void (title === 'This is what will be saved' && order.push(m)) }, deps);
  expect(order).toHaveLength(2);
  expect(order[1]).toBe('checks');
  expect(order[0]).toMatch(/Repos {9}A\/b\nOrchestrator {2}artanis-agent\nAccounts {6}claude, codex\nAuthor {8}artanis-agent · claude \(Claude Code\) · sonnet · high\nReviewer {6}tassadar-agent · codex \(Codex\) · gpt-test · high\nConfig {8}.*yes-recap\.json\nAccounts file /);
});

test('Ctrl+C at "Start Carrier now?" after the save is a no: the files stay and the closing line says what to run', async () => {
  const { deps, written } = fakeDeps();
  const { ui, asked } = quietUi();
  const out = join(dir, 'late-cancel.json');
  const questions: string[] = [];
  const spy: Ui = {
    ...ui,
    confirm: async (message, initialValue) => {
      questions.push(message);
      if (message === notNow) throw new Cancelled();
      return ui.confirm(message, initialValue);
    },
  };
  const result = await runInit({ repo: ['A/b'], out }, spy, deps);
  expect(result.start).toBe(false);
  expect(Object.keys(written)).toContain(out);
  expect(asked.at(-1)).toContain(`outro:Ready. Start it with: carrier --config ${out}`);
  expect(questions.at(-1)).toBe(notNow);
  expect(notNow).not.toContain('Ctrl+C');
});

test('Ctrl+C at an earlier question still cancels with nothing written', async () => {
  const { deps, written } = fakeDeps();
  const { ui } = quietUi();
  const spy: Ui = { ...ui, select: async (question) => (question.message === 'Save it?' ? Promise.reject(new Cancelled()) : ui.select(question)) };
  await expect(runInit({ repo: ['A/b'], out: join(dir, 'early-cancel.json') }, spy, deps)).rejects.toBeInstanceOf(Cancelled);
  expect(written).toEqual({});
});

test('without a terminal and without --yes, a file that is already there is refused with how to go on', async () => {
  const { deps, written } = fakeDeps({ exists: () => true });
  const { ui } = quietUi();
  const flags = { repo: ['A/b'], out: join(dir, 'there.json') };
  await expect(runInit(flags, { ...ui, interactive: false }, deps)).rejects.toThrow(/there\.json already exists: pass --yes to replace it, or --out to write another file/);
  expect(written).toEqual({});
});

test('--author and --reviewer together keep the file\'s failover without asking about it', async () => {
  const withFailover = { ...existing, failover: { triggers: ['usage_limit'], roles: { author: [{ provider: 'codex', model: 'gpt-test' }] } } };
  const { deps, written } = fakeDeps({ exists: () => true, readConfig: asFiles(withFailover) });
  const { ui, asked } = quietUi({ [existingKey]: 'edit' });
  await withHome(() => runInit({ author: 'claude:m1', reviewer: 'codex:m2', authorProfile: 'gh', reviewerProfile: 'gh', repo: ['A/b'] }, ui, deps));
  expect(asked.some((q) => /failover/i.test(q))).toBe(false);
  expect(JSON.parse(written[join(dir, 'home', 'engine.json')]!).failover.roles.author).toEqual([{ provider: 'codex', model: 'gpt-test' }]);
});

test('after good checks it shows what is waiting and offers to start; with failed checks it does neither', async () => {
  const notes: Record<string, string> = {};
  const good = fakeDeps({ readyEpics: async () => ({ 'AshuLab/carrier': 2, 'AshuLab/x': undefined }) });
  const { ui, asked: started } = quietUi({ [notNow]: true });
  const result = await runInit({ repo: ['A/b'], out: join(dir, 'z.json') }, { ...ui, note: (m, t) => void (notes[t] = m) }, good.deps);
  expect(result.start).toBe(true);
  expect(started.some((m) => m.startsWith('outro:'))).toBe(false); // the frame stays open for the arrival line
  expect(notes['Waiting for Carrier']).toBe('AshuLab/carrier: 2 epics marked ready\nAshuLab/x: could not read');

  let asked = 0;
  const bad = fakeDeps({ doctor: async () => [{ name: 'gh installed', status: 'fail' }], readyEpics: async () => (asked += 1, {}) });
  const failed = await runInit({ repo: ['A/b'], out: join(dir, 'z2.json') }, quietUi().ui, bad.deps);
  expect([failed.start, asked]).toEqual([false, 0]);
});

test('what cannot work at all stops before any question, each with how to fix it', async () => {
  const { ui, asked } = quietUi();
  await expect(runInit({ repo: ['A/b'] }, ui, fakeDeps({ which: (c) => c !== 'gh' }).deps)).rejects.toThrow(/Carrier needs these before it can run:\n {2}gh: install the GitHub CLI/);
  await expect(runInit({ repo: ['A/b'] }, ui, fakeDeps({ machine: fakeMachine({ resolveBinary: () => { throw new Error('not found'); } }) }).deps)).rejects.toThrow(/an agent CLI, any of these:\n {4}claude: install Claude Code .*\n {4}codex: .*\n {4}agy: /);
  expect(asked).toEqual([]); // nothing was asked
});

test('gh without a login is a warning, not a stop', async () => {
  const { ui, asked } = quietUi();
  await runInit({ repo: ['A/b'], out: join(dir, 'm2.json') }, ui, fakeDeps({ ghLogin: () => undefined }).deps);
  expect(asked.find((q) => q.startsWith('warn:gh is not logged in'))).toContain('gh auth login');
});

// Efforts: asked after each model, or given by flag; edit mode starts from the file's.
test('the effort of each role is asked after its model when the person changes them, written when chosen, and the config loads', async () => {
  const { deps, written } = fakeDeps();
  const { ui } = quietUi({ 'Model and effort: sonnet at high, change them?': true, 'Effort for the author': '\0unset', 'Model and effort: gpt-test at high, change them?': true, 'Effort for the reviewer': 'xhigh' });
  const out = join(dir, 'ef1.json');
  await runInit({ repo: ['A/b'], out }, ui, deps);
  const user = JSON.parse(written[out]!);
  expect(user.agents.author).not.toHaveProperty('effort'); // "the CLI's own" is not written
  expect(user.agents.reviewer.effort).toBe('xhigh');
  expect(user).not.toHaveProperty('identities');
  expect(loadConfig(defaults, user, providersWritten(written) as never).ok).toBe(true);
});

test('--yes with the effort flags writes them, and one outside the five levels is an error naming the flag', async () => {
  const { deps, written } = fakeDeps();
  const { ui, asked } = quietUi();
  const out = join(dir, 'ef2.json');
  await runInit({ repo: ['A/b'], authorProfile: 'forge:artanis-agent', reviewerProfile: 'gh', author: 'claude:m1', reviewer: 'codex:m2', authorEffort: 'low', reviewerEffort: 'max', out, yes: true }, ui, deps);
  expect(asked.filter((q) => !q.startsWith('outro') && !q.startsWith('checks:'))).toEqual([]);
  expect(JSON.parse(written[out]!).agents).toMatchObject({ author: { effort: 'low' }, reviewer: { effort: 'max' } });
  await expect(runInit({ repo: ['A/b'], authorEffort: 'Max', out: join(dir, 'ef3.json'), yes: true }, quietUi().ui, fakeDeps().deps)).rejects.toThrow('--author-effort "Max": expected low, medium, high, xhigh, max');
});

// Personas: a name and a prompt per role, asked right after its agent.
const titled = (role: string) => role.split(' ').map((w) => `${w[0]!.toUpperCase()}${w.slice(1)}`).join(' ');
const nameOf = (role: string) => `${titled(role)} persona: give it a name`;
const promptOf = (role: string) => `${titled(role)} persona: describe how it behaves`;
const gateOf = (role: string) => `Customise the ${role}'s persona?`;

test('the four persona flags skip their questions and reach the file', async () => {
  const { deps, written } = fakeDeps();
  const { ui, asked } = quietUi();
  const out = join(dir, 'p3.json');
  await runInit({ repo: ['A/b'], authorProfile: 'forge:artanis-agent', reviewerProfile: 'gh', author: 'codex:m1', reviewer: 'claude:m2', authorPersonaName: 'Ada', authorPersonaPrompt: 'Terse.', reviewerPersonaName: 'Rex', reviewerPersonaPrompt: 'Strict.', out }, ui, deps);
  expect(asked.filter((q) => q.includes(' persona: '))).toEqual([]);
  const agents = JSON.parse(written[out]!).agents;
  expect(agents.author.persona).toEqual({ name: 'Ada', prompt: 'Terse.' });
  expect(agents.reviewer.persona).toEqual({ name: 'Rex', prompt: 'Strict.' });
});

test('a persona flag that is empty, over the limit or has a line break fails and names the flag', async () => {
  const bad: Record<string, string> = {
    authorPersonaName: '',
    reviewerPersonaName: 'x'.repeat(41),
    authorPersonaPrompt: 'x'.repeat(4001),
    reviewerPersonaPrompt: '  ',
  };
  const flag = (key: string) => `--${key.replace(/[A-Z]/g, (c) => `-${c.toLowerCase()}`)}`;
  for (const [key, value] of Object.entries(bad)) {
    const { deps } = fakeDeps();
    await expect(runInit({ repo: ['A/b'], out: join(dir, 'p4.json'), yes: true, [key]: value }, quietUi().ui, deps)).rejects.toThrow(flag(key));
  }
  await expect(runInit({ repo: ['A/b'], out: join(dir, 'p4.json'), yes: true, authorPersonaName: 'a\nb' }, quietUi().ui, fakeDeps().deps)).rejects.toThrow('--author-persona-name');
});

test('an answer outside the limits is refused in the question', async () => {
  const { deps } = fakeDeps();
  const { ui } = quietUi({ [gateOf('author')]: true });
  const refused: Array<string | undefined> = [];
  await runInit({ repo: ['A/b'], out: join(dir, 'p5.json') }, { ...ui, text: async (o) => (o.message === nameOf('author') ? (refused.push(o.validate?.('x'.repeat(41)), o.validate?.('a\nb'), o.validate?.(''), o.validate?.('Ada')), 'Ada') : ui.text(o)) }, deps);
  expect(refused[0]).toBeDefined();
  expect(refused[1]).toBeDefined();
  expect(refused[2]).toBeUndefined(); // empty skips
  expect(refused[3]).toBeUndefined();
});

test('editing a persona: a dash clears the field, and clearing both leaves no persona', async () => {
  const withPersona = { ...existing, agents: { ...existing.agents, reviewer: { ...existing.agents.reviewer, persona: { name: 'Rex', prompt: 'Be strict.' } } } };
  const { deps, written } = fakeDeps({ exists: () => true, readConfig: asFiles(withPersona) });
  const { ui } = quietUi({ [gateOf('reviewer')]: true, [nameOf('reviewer')]: '-', [promptOf('reviewer')]: '-' });
  await withHome(() => runInit({}, ui, deps));
  expect(JSON.parse(written[join(dir, 'home', 'engine.json')]!).agents.reviewer).not.toHaveProperty('persona');
});

test('adding a lead reviewer asks its identity, provider, model and persona, and writes it to agents', async () => {
  const { deps, written } = fakeDeps();
  const { ui, asked } = quietUi({
    'Add a lead reviewer?': true,
    'GitHub profile for the lead reviewer': 'forge:tassadar-agent',
    'Which account runs the lead reviewer?': 'claude',
    'Model and effort: sonnet at high, change them?': [false, true],
    'Model for the lead reviewer': 'opus',
    [gateOf('lead reviewer')]: true,
    [nameOf('lead reviewer')]: 'Architect',
  });
  const out = join(dir, 'lead.json');
  await runInit({ repo: ['A/b'], out }, ui, deps);
  expect(asked).toContain('Add a lead reviewer?');
  expect(asked).toContain('GitHub profile for the lead reviewer');
  expect(asked).toContain('Which account runs the lead reviewer?');
  expect(asked).toContain('Model for the lead reviewer');

  const config = JSON.parse(written[out]!);
  expect(config.agents.leadReviewer).toEqual({
    profile: 'tassadar-agent',
    provider: 'claude',
    model: 'opus',
    effort: 'high',
    persona: { name: 'Architect' },
  });
  expect(loadConfig(defaults, config, providersWritten(written) as never).ok).toBe(true);
});

const changeMenu = 'Which part do you want to change?';

/** The Ui with an Esc the first time each of these questions is asked (once each), and a record of the starting point every question was shown with. */
function withEsc(base: Ui, escapeAt: string[]) {
  const pending = [...escapeAt];
  const starts: Record<string, unknown[]> = {};
  const gate = (message: string, start: unknown) => {
    (starts[message] ??= []).push(start);
    const at = pending.indexOf(message);
    if (at >= 0) {
      pending.splice(at, 1);
      throw new Back();
    }
  };
  const ui: Ui = {
    ...base,
    select: async (o) => (gate(o.message, o.initialValue), base.select(o)),
    confirm: async (m, i) => (gate(m, i), base.confirm(m, i)),
    text: async (o) => (gate(o.message, o.defaultValue), base.text(o)),
    multiselect: async (o) => (gate(o.message, o.initialValues), base.multiselect(o)),
  };
  return { ui, starts };
}

test('Esc at the very first question leaves as Ctrl+C does, and nothing is written', async () => {
  const { deps, written } = fakeDeps();
  const { ui } = withEsc(quietUi().ui, ['Add another account?']);
  await expect(runInit({ repo: ['A/b'], out: join(dir, 'first.json') }, ui, deps)).rejects.toBeInstanceOf(Cancelled);
  expect(written).toEqual({});
});

test('Ctrl+C at any question before Save leaves with nothing written', async () => {
  const { deps, written } = fakeDeps();
  const { ui } = quietUi();
  const spy: Ui = { ...ui, select: async (o) => (o.message === 'Which account runs the reviewer?' ? Promise.reject(new Cancelled()) : ui.select(o)) };
  await expect(runInit({ repo: ['A/b'], out: join(dir, 'ctrlc.json') }, spy, deps)).rejects.toBeInstanceOf(Cancelled);
  expect(written).toEqual({});
});

test('Esc at the recap goes back to the last question', async () => {
  const { deps } = fakeDeps();
  const { ui, starts } = withEsc(quietUi({ [notNow]: false }).ui, ['Save it?']);
  await runInit({ repo: ['A/b'], out: join(dir, 'recap-esc.json') }, ui, deps);
  expect(starts["Use Solve's skills for every role?"]).toEqual([true, true]);
});

test('going back across the repo listing or an added bot calls them zero more times', async () => {
  let listed = 0;
  let added = 0;
  const bots = [{ name: 'artanis-agent' }];
  const { deps } = fakeDeps({
    which: () => true,
    listRepos: () => ((listed += 1), { names: ['AshuLab/carrier'], hasMore: false }),
    forgeAgents: () => [...bots],
    forgeAdd: () => ((added += 1), bots.push({ name: 'new-agent' }), true),
  });
  const base = quietUi({ 'GitHub profile for the author': ['\0add', 'forge:new-agent'], 'Repos to watch': 'AshuLab/carrier', [notNow]: false });
  // Esc at the repos, then at the last question of the reviewer's block: both are before the listing and the bot
  const { ui } = withEsc(base.ui, ['Repos to watch', 'Add a lead reviewer?']);
  await runInit({ out: join(dir, 'zero.json') }, ui, deps);
  expect([listed, added]).toEqual([1, 1]);
});

test('Esc at "Start Carrier now?" after the save counts as no, like Ctrl+C', async () => {
  const { deps } = fakeDeps();
  const { ui } = quietUi();
  const spy: Ui = { ...ui, confirm: async (m, i) => (m === notNow ? Promise.reject(new Back()) : ui.confirm(m, i)) };
  const done = await runInit({ repo: ['A/b'], out: join(dir, 'late-esc.json') }, spy, deps);
  expect(done.start).toBe(false);
});

test('asking Antigravity which models it has shows a loading line, once, even when Esc runs the block again', async () => {
  const waits: string[] = [];
  let calls = 0;
  const { ui } = quietUi({ 'Which account runs the author?': 'agy', [notNow]: false });
  const spy: Ui = { ...withEsc(ui, ["Customise the author's persona?"]).ui, busy: (message, work) => (waits.push(message), work()) };
  const { deps } = fakeDeps({ machine: fakeMachine({ resolveBinary: (name) => `/opt/bin/${name}` }), agyModels: () => (calls++, [{ value: 'gemini-4-hydrogen-high', label: 'gemini-4-hydrogen-high' }]) });
  await runInit({ repo: ['A/b'], out: join(dir, 'busy-agy.json') }, spy, deps);
  expect(waits.filter((w) => w.startsWith('Asking Antigravity'))).toHaveLength(1);
  expect(calls).toBe(1);
});

test('editing a config starts the orchestrator from the file, and an unattended run makes it the author', async () => {
  const { deps } = fakeDeps({ exists: () => true, readConfig: asFiles(existing) });
  const seen: (string | undefined)[] = [];
  const { ui } = quietUi({ [existingKey]: 'edit' });
  const spy: Ui = { ...ui, select: async (o) => (o.message === 'GitHub profile for the orchestrator' && seen.push(String(o.initialValue)), ui.select(o)) };
  await withHome(() => runInit({}, spy, deps));
  expect(seen).toEqual(['forge:tassadar-agent']);

  const { deps: unattended, written } = fakeDeps();
  const out = join(dir, 'q.json');
  await runInit({ repo: ['A/b'], authorProfile: 'gh', reviewerProfile: 'forge:artanis-agent', author: 'claude:m1', reviewer: 'codex:m2', out, yes: true }, quietUi().ui, unattended);
  expect(JSON.parse(written[out]!).orchestratorProfile).toBe('gh');
});

// the real writing code, in a scratch Carrier folder and with no socket
const viaModule = () => ({ ...fakeDeps().deps, writeConfig: realDeps.writeConfig });

test('the two files are written by the config writing module: --out chooses engine.json, providers.json stays in the Carrier folder and no temporary file is left', async () => {
  const folder = join(dir, 'module', 'carrier');
  const out = join(dir, 'module', 'elsewhere', 'engine.json');
  await runInit({ repo: ['A/b'], out, yes: true }, quietUi().ui, viaModule(), folder);
  expect(Object.keys(JSON.parse(readFileSync(out, 'utf8')))).toContain('repos');
  expect(JSON.parse(readFileSync(join(folder, 'providers.json'), 'utf8')).providers).toHaveProperty('claude');
  expect(readFileSync(out, 'utf8')).toMatch(/\n$/);
  expect(readdirSync(folder)).toEqual(['providers.json']);
  expect(readdirSync(join(dir, 'module', 'elsewhere'))).toEqual(['engine.json']);
});

test('a providers.json the writing module refuses is left as it was, the refusal\'s words are the error and engine.json is not written', async () => {
  const folder = join(dir, 'refused', 'carrier');
  mkdirSync(folder, { recursive: true });
  writeFileSync(join(folder, 'providers.json'), '{ not json');
  const out = join(folder, 'engine.json');
  await expect(runInit({ repo: ['A/b'], out, yes: true }, quietUi().ui, viaModule(), folder)).rejects.toThrow(`${join(folder, 'providers.json')} is not valid JSON, so it was not changed`);
  expect(readFileSync(join(folder, 'providers.json'), 'utf8')).toBe('{ not json');
  expect(readdirSync(folder)).toEqual(['providers.json']);
});

// The order, the failover rule, the accounts kept and the wording, all through `runInit`.

test('failover needs two accounts: with one the block says so and asks nothing, and the steps chosen with two are written under failover.roles', async () => {
  const one = fakeDeps({ machine: fakeMachine({ resolveBinary: (name) => {
      if (name === 'claude') return '/opt/bin/claude';
      throw new Error('missing');
    } }) });
  const alone = quietUi({ [moreKey]: [true, false], [nameKey]: 'Seguridad', 'Add a lead reviewer?': true });
  await runInit({ repo: ['A/b'], out: join(dir, 'one.json') }, withEsc(alone.ui, ['Add a lead reviewer?']).ui, one.deps);
  expect(alone.asked.some((m) => m.startsWith('Turn failover on'))).toBe(false);
  // once for the whole run, whatever the number of roles and the Esc that ran the blocks again
  expect(alone.notes.filter((n) => n.title === 'Failover').map((n) => n.message)).toEqual(['Failover needs a second account, so no role has one.']);

  const two = fakeDeps();
  const out = join(dir, 'two.json');
  const { ui } = quietUi({ 'Turn failover on for the author? When it runs out of credits it moves to the steps you list, each an account and a model.': true, 'Failover for the author: which account goes first?': 'codex', 'Failover for the author: which account goes second?': '\0done' });
  await runInit({ repo: ['A/b'], out }, ui, two.deps);
  expect(JSON.parse(two.written[out]!).failover.roles.author).toEqual([{ provider: 'codex', model: 'gpt-test' }]);
});

test('every account providers.json already held is still there after --yes, "Start over", an edit and a new file', async () => {
  const held = { claude: { harness: 'claude' }, 'claude-work': { harness: 'claude', configDir: '~/.claude-work', model: 'opus' } };
  const engineFile = { ...existing, providers: undefined, agents: { ...existing.agents, reviewer: { profile: 'gh', provider: 'claude-work', model: 'opus' } } }; // accounts are not engine.json's, and the file names only accounts the file of accounts holds
  const files = (path: string) => (path.endsWith('providers.json') ? { providers: held } : JSON.parse(JSON.stringify(engineFile)));
  const run = async (flags: Parameters<typeof runInit>[0], answers: Record<string, string | boolean> = {}) => {
    const { deps, written } = fakeDeps({ exists: (path) => path.endsWith('providers.json') || path.endsWith('engine.json'), readConfig: files });
    const { ui, notes } = quietUi({ [notNow]: false, ...answers });
    await withHome(() => runInit({ repo: ['A/b'], ...flags }, ui, deps));
    return { accounts: providersWritten(written, join(dir, 'home')), notes };
  };
  for (const accounts of [
    (await run({ yes: true, out: join(dir, 'held-yes.json') })).accounts,
    (await run({ out: join(dir, 'held-new.json') })).accounts,
    (await run({}, { [existingKey]: 'fresh' })).accounts,
    (await run({}, { [existingKey]: 'edit' })).accounts,
  ]) {
    expect(accounts.claude).toEqual({ harness: 'claude' });
    expect(accounts['claude-work']).toEqual(held['claude-work']); // its own folder and settings
    expect(accounts.codex).toEqual({ harness: 'codex' }); // the harness found with no account is added under its name
  }
  const { notes } = await run({ out: join(dir, 'held-note.json') });
  const text = notes.map((n) => n.message).join('\n');
  expect(text).toContain('kept as they are');
  expect(text).not.toMatch(/replace/i);
});

test('no message, note, option or warning of a full run says "identity" or "fallback": the words are profile and failover', async () => {
  const spoken: string[] = [];
  const { ui, notes } = quietUi({
    'Add another account?': [true, false],
    'Which agent CLI runs this account?': 'claude',
    'Which account runs the author?': 'claude',
    'Which account runs the reviewer?': 'codex',
    'Model and effort: sonnet at high, change them?': true,
    "Customise the author's persona?": true,
    'Author persona: give it a name': 'Rex',
    'Author persona: describe how it behaves': 'Be rigorous.',
    'Turn failover on for the author? When it runs out of credits it moves to the steps you list, each an account and a model.': true,
    'Failover for the author: which account goes first?': 'codex',
    'Failover for the author: which account goes second?': '\0done',
    'Add a lead reviewer?': true,
    'Save it?': ['change', 'save'],
    [notNow]: false,
  });
  const record = (...parts: (string | undefined)[]) => void spoken.push(...parts.filter((p): p is string => p !== undefined));
  const spy: Ui = {
    ...ui,
    warn: (m) => (record(m), ui.warn(m)),
    select: async (o) => (record(o.message, ...o.options.flatMap((x) => [x.label, x.hint])), ui.select(o)),
    text: async (o) => (record(o.message, o.placeholder), ui.text(o)),
    confirm: async (m, i) => (record(m), ui.confirm(m, i)),
    multiselect: async (o) => (record(o.message, ...Object.values(o.options).flat().flatMap((x) => [x.label, x.hint])), ui.multiselect(o)),
    check: (c) => (record(c.name), ui.check(c)),
  };
  const { deps } = fakeDeps({ listRepos: () => ({ names: ['AshuLab/carrier'], hasMore: false }), configFolders: () => ['/home/x/.claude-2'] });
  await runInit({ out: join(dir, 'words.json') }, spy, deps);
  record(...notes.flatMap((n) => [n.title, n.message]));
  expect(spoken.length).toBeGreaterThan(40);
  expect(spoken.filter((m) => /identit|fallback/i.test(stripVTControlCharacters(m)))).toEqual([]);
});

// Extra reviewers: the loop, the cap, the name and the type, edit mode and the written file.

const moreKey = 'Add another reviewer?';
const nameKey = 'What is this extra reviewer called?';
const typeKey = 'What does it look at? A type, like general, security or ux';
const flagged: InitFlags = { repo: ['A/b'], authorProfile: 'forge:artanis-agent', reviewerProfile: 'gh', author: 'claude:m1', reviewer: 'codex:m2' };

test('the name has no suggestion and a blank answer asks again, and so does one that another reviewer has, without regard to case', async () => {
  const { ui, asked } = quietUi({ [moreKey]: [true, true, false], [nameKey]: ['', '   ', 'Seguridad', 'SEGURIDAD', 'Usabilidad'] });
  const seen: unknown[] = [];
  const spy: Ui = { ...ui, text: async (o) => (o.message === nameKey && seen.push(o.defaultValue), ui.text(o)) };
  const { deps, written } = fakeDeps();
  const out = join(dir, 'extras-name.json');
  await runInit({ repo: ['A/b'], out }, spy, deps);
  expect(asked.filter((m) => m === nameKey)).toHaveLength(5);
  expect(seen).toEqual([undefined, undefined, undefined, undefined, undefined]);
  expect(asked.filter((m) => m.startsWith('warn:'))).toEqual(['warn:a name is required: try another name', 'warn:a name is required: try another name', 'warn:another extra reviewer already has that name: try another name']);
  expect(Object.keys(JSON.parse(written[out]!).agents.extraReviewers)).toEqual(['seguridad', 'usabilidad']);
});

test('the type starts on general, and a type that is not a slug asks again', async () => {
  const { ui, asked } = quietUi({ [moreKey]: [true, false], [nameKey]: 'Seguridad', [typeKey]: ['Not A Slug', 'security'] });
  const starts: unknown[] = [];
  const spy: Ui = { ...ui, text: async (o) => (o.message === typeKey && starts.push(o.defaultValue), ui.text(o)) };
  const { deps, written } = fakeDeps();
  const out = join(dir, 'extras-type.json');
  await runInit({ repo: ['A/b'], out }, spy, deps);
  expect(starts).toEqual(['general', 'general']);
  expect(asked.filter((m) => m.startsWith('warn:'))).toHaveLength(1);
  expect(JSON.parse(written[out]!).agents.extraReviewers.seguridad.type).toBe('security');
});

test('--extra-reviewer-provider declares a local-server account for the reviewer it names, under --yes and interactively', async () => {
  const yes = fakeDeps();
  const yesOut = join(dir, 'extras-provider-yes.json');
  const folder = join(dir, 'carrier-home-extras-provider');
  await runInit({ ...flagged, yes: true, out: yesOut, extraReviewer: ['Usabilidad=claude:sonnet'], extraReviewerProvider: ['Usabilidad=ollama'] }, quietUi().ui, yes.deps, folder);
  expect(providersWritten(yes.written, folder)['claude-usabilidad']).toEqual({ harness: 'claude', provider: 'ollama' });
  expect(JSON.parse(yes.written[yesOut]!).agents.extraReviewers.usabilidad).toMatchObject({ provider: 'claude-usabilidad', model: 'sonnet' });

  const interactive = fakeDeps();
  const { ui, asked } = quietUi({ [typeKey]: 'ux', "Customise the extra reviewer's persona?": false });
  const out = join(dir, 'extras-provider-interactive.json');
  await runInit({ repo: ['A/b'], out, extraReviewer: ['Usabilidad=claude:sonnet'], extraReviewerProvider: ['Usabilidad=ollama'] }, ui, interactive.deps, folder);
  expect(asked).not.toContain('Which account runs the extra reviewer?');
  expect(providersWritten(interactive.written, folder)['claude-usabilidad']).toEqual({ harness: 'claude', provider: 'ollama' });
  expect(JSON.parse(interactive.written[out]!).agents.extraReviewers.usabilidad).toMatchObject({ provider: 'claude-usabilidad', model: 'sonnet' });
});

test('two --extra-reviewer flags create two reviewers in the order given, each field flag sets the reviewer it names and no other, and the failover repeats in order', async () => {
  const { deps, written } = fakeDeps();
  const out = join(dir, 'extras-yes-two.json');
  await runInit(
    {
      ...flagged,
      yes: true,
      out,
      extraReviewer: ['Usabilidad=codex:gpt-5', 'Seguridad API=claude:opus'],
      extraReviewerType: ['seguridad api=security'],
      extraReviewerProfile: ['Usabilidad=gh'],
      extraReviewerEffort: ['Seguridad API=low'],
      extraReviewerPersonaName: ['Usabilidad=Ada'],
      extraReviewerPersonaPrompt: ['Usabilidad=Looks at the screens.'],
      extraReviewerFailover: ['Seguridad API=codex:gpt-5', 'Seguridad API=claude'],
    },
    quietUi().ui,
    deps,
  );
  const extras = JSON.parse(written[out]!).agents.extraReviewers;
  expect(Object.keys(extras)).toEqual(['usabilidad', 'seguridad-api']);
  expect(extras.usabilidad).toMatchObject({ name: 'Usabilidad', type: 'general', profile: 'gh', model: 'gpt-5', persona: { name: 'Ada', prompt: 'Looks at the screens.' } });
  expect(extras.usabilidad.effort).not.toBe('low'); // the effort flag was Seguridad API's
  expect(extras.usabilidad).not.toHaveProperty('failover');
  expect(extras['seguridad-api']).toMatchObject({ name: 'Seguridad API', type: 'security', model: 'opus', effort: 'low', failover: [{ provider: 'codex', model: 'gpt-5' }, { provider: 'claude' }] });
  expect(extras['seguridad-api']).not.toHaveProperty('persona');
  expect(extras['seguridad-api'].profile).not.toBe('gh'); // the profile flag was Usabilidad's
});

test('a name asked for after a flagged one cannot repeat it', async () => {
  const { ui, asked } = quietUi({ [moreKey]: [true, false], [nameKey]: ['seguridad api', 'Usabilidad'] });
  const { deps, written } = fakeDeps();
  const out = join(dir, 'extras-interactive-dup.json');
  await runInit({ repo: ['A/b'], out, extraReviewer: ['Seguridad API=claude:sonnet'] }, ui, deps);
  expect(asked.filter((m) => m.startsWith('warn:'))).toContain('warn:another extra reviewer already has that name: try another name');
  expect(Object.keys(JSON.parse(written[out]!).agents.extraReviewers)).toEqual(['seguridad-api', 'usabilidad']);
});

const withExtras = {
  ...existing,
  agents: {
    ...existing.agents,
    extraReviewers: {
      'seguridad-api': { type: 'security', name: 'Seguridad API', profile: 'gh', provider: 'claude', model: 'opus', effort: 'low', skills: { review: { review: 'mine' } }, failover: [{ provider: 'codex' }] },
      usabilidad: { type: 'ux', name: 'Usabilidad', profile: 'tassadar-agent', provider: 'codex', model: 'gpt-x', skills: { review: { publish: null } } },
    },
  },
};
const editWith = async (file: object, answers: Record<string, boolean | string | (boolean | string)[]> = {}) => {
  const { deps, written } = fakeDeps({ exists: () => true, readConfig: asFiles(file as Record<string, unknown>) });
  const base = quietUi({ [existingKey]: 'edit', [notNow]: false, ...answers });
  const starts: Record<string, unknown> = {};
  const spy: Ui = {
    ...base.ui,
    text: async (o) => ((starts[o.message] ??= o.defaultValue), base.ui.text(o)),
    confirm: async (m, i) => ((starts[m] ??= i), base.ui.confirm(m, i)),
  };
  await withHome(() => runInit({}, spy, deps));
  return { agents: JSON.parse(written[join(dir, 'home', 'engine.json')]!).agents, asked: base.asked, starts };
};

test('in edit mode each extra reviewer of the map is walked in its order from its name and type, and the file keeps its key, skills and failover', async () => {
  const { agents, asked, starts } = await editWith(withExtras);
  expect(asked.filter((m) => /^(Keep .*\?|Add .*reviewer\?)$/.test(m) || m === nameKey || m === typeKey)).toEqual(['Keep Seguridad API?', nameKey, typeKey, 'Keep Usabilidad?', nameKey, typeKey, moreKey, 'Add a lead reviewer?']);
  expect(starts['Keep Seguridad API?']).toBe(true);
  expect(starts[moreKey]).toBe(false);
  expect(agents.extraReviewers).toEqual(withExtras.agents.extraReviewers);
  expect(Object.keys(agents.extraReviewers)).toEqual(['seguridad-api', 'usabilidad']);
});

test('in edit mode the name and type start from the file\'s, and a new name keeps the key', async () => {
  const { agents, starts } = await editWith(withExtras, { [nameKey]: ['Seguridad Web', 'Usabilidad'], [typeKey]: ['appsec', 'ux'] });
  expect(starts[nameKey]).toBe('Seguridad API');
  expect(starts[typeKey]).toBe('security');
  expect(agents.extraReviewers['seguridad-api']).toMatchObject({ name: 'Seguridad Web', type: 'appsec', skills: { review: { review: 'mine' } } });
  expect(Object.keys(agents.extraReviewers)).toEqual(['seguridad-api', 'usabilidad']);
});

test('in edit mode a No drops that extra and the ones after it, and none left removes the key', async () => {
  expect((await editWith(withExtras, { 'Keep Usabilidad?': false })).agents.extraReviewers).toEqual({ 'seguridad-api': withExtras.agents.extraReviewers['seguridad-api'] });
  expect((await editWith(withExtras, { 'Keep Seguridad API?': false })).agents).not.toHaveProperty('extraReviewers');
});

test('a file whose extraReviewers is a list is not edited: the first error names the map, and the wizard asks what to do and writes nothing', async () => {
  const list = { ...existing, agents: { ...existing.agents, extraReviewers: [{ profile: 'gh', provider: 'claude', model: 'opus' }] } };
  const { deps, written } = fakeDeps({ exists: () => true, readConfig: asFiles(list) });
  const { ui, asked } = quietUi({ [existingKey]: 'edit', [notNow]: false });
  const options: string[] = [];
  const spy: Ui = { ...ui, select: async (o) => (options.push(...o.options.map((option) => option.value)), ui.select(o)) };
  await withHome(() => runInit({}, spy, deps).catch((error) => expect(error).toBeInstanceOf(Cancelled))); // the default answer leaves it
  expect(asked.find((m) => m.startsWith('warn:'))).toMatch(/does not validate, first error: agents\.extraReviewers: must be a map from a key to a reviewer, not a list/);
  expect(asked).toContain('What do you want to do with it?');
  expect(options.slice(-3)).toEqual(['fresh', 'elsewhere', 'cancel']);
  expect(written).toEqual({});
});

test('Esc back to an extra reviewer\'s name, changing it, keeps the answers given to the block\'s other questions as the starting points', async () => {
  const model = 'Model and effort: gpt-test at high, change them?';
  const { ui, asked } = quietUi({ [moreKey]: [true, false], [nameKey]: ['Seguridad', 'Seguridad Web'], [typeKey]: 'security', 'Which account runs the extra reviewer?': 'codex', "Customise the extra reviewer's persona?": true, 'Extra Reviewer persona: give it a name': 'Sentinel' });
  // Esc, in this order: at the lead question, then at each question that comes up from the end of the block back to the type, which goes back to the name.
  const backs = ['Add a lead reviewer?', moreKey, 'Turn failover on for the extra reviewer', 'Extra Reviewer persona: describe', 'Extra Reviewer persona: give it a name', "Customise the extra reviewer's persona?", 'Model and effort', 'Which account runs the extra reviewer?', 'GitHub profile for the extra reviewer', typeKey];
  const starts: Record<string, unknown[]> = {};
  let next = 0;
  const gate = (message: string, start: unknown) => {
    (starts[message] ??= []).push(start);
    if (message.startsWith(backs[next] ?? '\0')) {
      next++;
      throw new Back();
    }
  };
  const spy: Ui = {
    ...ui,
    select: async (o) => (gate(o.message, o.initialValue), ui.select(o)),
    confirm: async (m, i) => (gate(m, i), ui.confirm(m, i)),
    text: async (o) => (gate(o.message, o.defaultValue), ui.text(o)),
  };
  const { deps, written } = fakeDeps();
  const out = join(dir, 'extras-rename.json');
  await runInit({ repo: ['A/b'], out }, spy, deps);
  expect(next).toBe(backs.length);
  expect(starts[nameKey]).toEqual([undefined, 'Seguridad']); // the name starts from the one before, and nothing is suggested the first time
  expect(starts[typeKey]!.at(-1)).toBe('security');
  expect(starts['Which account runs the extra reviewer?']!.at(-1)).toBe('codex');
  expect(starts["Customise the extra reviewer's persona?"]!.at(-1)).toBe(true);
  expect(starts['Extra Reviewer persona: give it a name']!.at(-1)).toBe('Sentinel');
  expect(asked.filter((m) => m === model).length).toBeGreaterThan(1);
  const extras = JSON.parse(written[out]!).agents.extraReviewers;
  expect(Object.keys(extras)).toEqual(['seguridad-web']);
  expect(extras['seguridad-web']).toMatchObject({ name: 'Seguridad Web', type: 'security', provider: 'codex', persona: { name: 'Sentinel' } });
});

test('the recap\'s "Change an answer" lists each extra reviewer by its name and the next one to add, and a jump to one asks only its questions', async () => {
  const { deps, written } = fakeDeps();
  const base = quietUi({ [moreKey]: [true, false], [nameKey]: ['Seguridad', 'Seguridad Web'], 'Save it?': ['change', 'save'], [changeMenu]: 'extra-1', [notNow]: false });
  const labels: string[] = [];
  const spy: Ui = { ...base.ui, select: async (o) => (o.message === changeMenu && labels.push(...o.options.map((option) => option.label)), base.ui.select(o)) };
  const out = join(dir, 'extras-jump.json');
  await runInit({ repo: ['A/b'], out }, spy, deps);
  expect(labels).toEqual(['AI accounts', 'Orchestrator GitHub profile', 'Author', 'Reviewer', 'Seguridad', 'Extra reviewer', 'Lead reviewer', 'Skills', 'Repos to watch']);
  expect(base.asked.filter((m) => m === nameKey)).toHaveLength(2);
  expect(base.asked.filter((m) => m === 'GitHub profile for the author')).toHaveLength(1); // the author's block was not asked again
  expect(Object.keys(JSON.parse(written[out]!).agents.extraReviewers)).toEqual(['seguridad-web']);
});

test('Esc at "Which part do you want to change?" goes back to "Save it?" and drops no answer', async () => {
  const { deps, written } = fakeDeps();
  const base = quietUi({ 'Save it?': ['change', 'save'], [notNow]: false });
  const { ui } = withEsc(base.ui, [changeMenu]);
  const out = join(dir, 'menu-esc.json');
  await runInit({ repo: ['A/b'], out }, ui, deps);
  expect(base.asked.filter((q) => q === 'Save it?')).toHaveLength(2); // the menu, Esc, and the recap's own question again
  expect(base.asked.filter((q) => q === 'Add a lead reviewer?')).toHaveLength(1); // the last answer was not dropped and asked again
  expect(JSON.parse(written[out]!).agents.reviewer.provider).toBe('codex');
});

test('Esc at the first question of a block the recap jumped to returns to the recap, with the block as it was', async () => {
  const { deps, written } = fakeDeps();
  const base = quietUi({ 'Save it?': ['change', 'save'], [changeMenu]: 'reviewer', [notNow]: false });
  let jumped = false;
  let escaped = false;
  const ui: Ui = {
    ...base.ui,
    select: async (o) => {
      if (o.message === changeMenu) jumped = true;
      if (jumped && !escaped && o.message === 'GitHub profile for the reviewer') {
        escaped = true;
        throw new Back();
      }
      return base.ui.select(o);
    },
  };
  const out = join(dir, 'jump-esc.json');
  await runInit({ repo: ['A/b'], out }, ui, deps);
  expect(escaped).toBe(true);
  expect(base.asked.filter((q) => q === 'Save it?')).toHaveLength(2); // back at the recap, not in the author's block
  expect(base.asked.filter((q) => q.startsWith('Turn failover on for the author'))).toHaveLength(1);
  expect(base.asked.filter((q) => q === 'GitHub profile for the reviewer')).toHaveLength(1); // the jump was abandoned, not asked on
  expect(JSON.parse(written[out]!).agents.reviewer.model).toBe('gpt-test');
});
