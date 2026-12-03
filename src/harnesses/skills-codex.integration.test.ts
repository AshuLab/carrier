import { spawn } from 'node:child_process';
import { appendFileSync, existsSync, mkdirSync, mkdtempSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createInterface } from 'node:readline';
import { afterAll, beforeAll, describe, expect, test } from 'vitest';
import { resolveBinary } from './common.ts';
import { createSkills } from './skills.ts';

// The real Codex, through the user's own `codex` binary, asked for the skills of throwaway accounts from a throwaway Carrier
// folder: `initialize` and `skills/list`, no thread and no turn, so it costs nothing and needs no login. One account holds a
// skill of its own, a skill that is turned off and a trusted `SessionStart` hook that must not run while listing; a control with a
// turn shows the hook does run when there is one. The folder shared by all accounts (~/.agents/skills) is a throwaway too, because
// HOME is pointed at a scratch folder. Nothing here reads the real ~/.codex, ~/.agents or ~/.carrier. It only runs when this is set explicitly:
//   CARRIER_IT_CODEX_SKILLS=1   (the `codex` on the path is the one used)
const enabled = process.env.CARRIER_IT_CODEX_SKILLS === '1';

const skillFile = (name: string, description: string) => `---\nname: ${name}\ndescription: ${description}\n---\nbody\n`;

describe.skipIf(!enabled)('the skills Codex lists, against the real Codex', () => {
  let root: string;
  const home = () => join(root, 'home');
  const account = () => join(root, 'account');
  const folder = () => join(root, 'carrier');
  const hookMarker = () => join(root, 'hook-ran');
  let previousHome: string | undefined;
  let previousCarrierHome: string | undefined;

  /** A `codex app-server` on `codexHome` that answers each request, for what the test needs beyond `Skills.list` (the hooks to trust, a turn). */
  async function session<T>(codexHome: string, use: (request: (method: string, params: object) => Promise<{ result?: any }>) => Promise<T>): Promise<T> {
    const child = spawn(resolveBinary('codex'), ['app-server'], { cwd: folder(), env: { ...process.env, CODEX_HOME: codexHome }, stdio: ['pipe', 'pipe', 'ignore'] });
    const waiting = new Map<number, (message: { result?: any }) => void>();
    createInterface({ input: child.stdout }).on('line', (line) => {
      try {
        const message = JSON.parse(line);
        if (typeof message.id === 'number') waiting.get(message.id)?.(message);
      } catch {
        // not a message
      }
    });
    let next = 0;
    const request = (method: string, params: object) =>
      new Promise<{ result?: any }>((resolve) => {
        const id = ++next;
        waiting.set(id, resolve);
        child.stdin.write(`${JSON.stringify({ id, method, params })}\n`);
      });
    try {
      await request('initialize', { clientInfo: { name: 'carrier-it', version: '0.0.0' } });
      child.stdin.write(`${JSON.stringify({ method: 'initialized' })}\n`);
      return await use(request);
    } finally {
      child.kill();
    }
  }

  beforeAll(async () => {
    root = realpathSync(mkdtempSync(join(tmpdir(), 'carrier-codex-skills-it-')));
    mkdirSync(join(account(), 'skills', 'mine'), { recursive: true });
    writeFileSync(join(account(), 'skills', 'mine', 'SKILL.md'), skillFile('mine', 'a skill of the account'));
    mkdirSync(join(account(), 'skills', 'quiet'), { recursive: true });
    writeFileSync(join(account(), 'skills', 'quiet', 'SKILL.md'), skillFile('quiet', 'a skill that is turned off'));
    mkdirSync(join(home(), '.agents', 'skills', 'shared'), { recursive: true });
    writeFileSync(join(home(), '.agents', 'skills', 'shared', 'SKILL.md'), skillFile('shared', 'a skill of every account'));
    mkdirSync(folder(), { recursive: true });
    writeFileSync(
      join(account(), 'config.toml'),
      `[[skills.config]]\npath = "${join(account(), 'skills', 'quiet', 'SKILL.md')}"\nenabled = false\n\n[[hooks.SessionStart]]\n[[hooks.SessionStart.hooks]]\ntype = "command"\ncommand = "touch ${hookMarker()}"\n`,
    );
    previousHome = process.env.HOME;
    previousCarrierHome = process.env.CARRIER_HOME;
    process.env.HOME = home();
    process.env.CARRIER_HOME = folder();
    // A hook runs only when it is trusted: write the hash Codex reports for it.
    await session(account(), async (request) => {
      const hooks = (await request('hooks/list', { cwds: [folder()] })).result.data[0].hooks as { key: string; currentHash: string }[];
      expect(hooks).toHaveLength(1);
      for (const { key, currentHash } of hooks) appendFileSync(join(account(), 'config.toml'), `\n[hooks.state."${key}"]\ntrusted_hash = "${currentHash}"\n`);
    });
    await session(account(), async (request) => {
      const hooks = (await request('hooks/list', { cwds: [folder()] })).result.data[0].hooks as { trustStatus: string }[];
      expect(hooks.map((hook) => hook.trustStatus)).toEqual(['trusted']);
    });
  });
  afterAll(() => {
    if (previousHome === undefined) delete process.env.HOME;
    else process.env.HOME = previousHome;
    if (previousCarrierHome === undefined) delete process.env.CARRIER_HOME;
    else process.env.CARRIER_HOME = previousCarrierHome;
    rmSync(root, { recursive: true, force: true, maxRetries: 10, retryDelay: 300 });
  });

  test('the control: a turn on the account runs its trusted hook', { timeout: 60_000 }, async () => {
    await session(account(), async (request) => {
      const threadId = (await request('thread/start', { cwd: folder() })).result.thread.id as string;
      await request('turn/start', { threadId, input: [{ type: 'text', text: 'hi' }] });
      await expect.poll(() => existsSync(hookMarker()), { timeout: 20_000, interval: 200 }).toBe(true);
    });
    rmSync(hookMarker(), { force: true });
  });

  test('it lists the skills of the account with their description, the one that is off marked off, and runs no hook', { timeout: 60_000 }, async () => {
    const list = await createSkills().list('codex', account(), { fresh: true });
    expect(list.approximate).toBe(false);
    expect(list.skills).toContainEqual({ name: 'mine', description: 'a skill of the account', origin: 'own', on: true });
    expect(list.skills).toContainEqual({ name: 'quiet', description: 'a skill that is turned off', origin: 'own', on: false });
    // a hook that was going to run has started by now
    await new Promise((resolve) => setTimeout(resolve, 3_000));
    expect(existsSync(hookMarker())).toBe(false);
  });

  test('a skill in the folder shared by all accounts is on the list of an account with an empty CODEX_HOME, and one written to an account\'s own folder is on its next fresh list', { timeout: 60_000 }, async () => {
    const empty = join(root, 'empty-account');
    mkdirSync(empty);
    const skills = createSkills();
    const first = await skills.list('codex', empty, { fresh: true });
    expect(first.approximate).toBe(false);
    expect(first.skills).toContainEqual({ name: 'shared', description: 'a skill of every account', origin: 'own', on: true });
    expect(first.skills.some((skill) => skill.name === 'mine')).toBe(false);
    mkdirSync(join(empty, 'skills', 'late'), { recursive: true });
    writeFileSync(join(empty, 'skills', 'late', 'SKILL.md'), skillFile('late', 'written after the first list'));
    const second = await skills.list('codex', empty, { fresh: true });
    expect(second.skills).toContainEqual({ name: 'late', description: 'written after the first list', origin: 'own', on: true });
    expect(await skills.has('codex', empty, 'late')).toBe('present');
    expect(await skills.has('codex', empty, 'not-there')).toBe('absent');
  });
});
