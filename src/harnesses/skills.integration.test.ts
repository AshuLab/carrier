import { existsSync, mkdirSync, mkdtempSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { query } from '@anthropic-ai/claude-agent-sdk';
import { afterAll, beforeAll, describe, expect, test } from 'vitest';
import { resolveBinary } from './common.ts';
import { createSkills } from './skills.ts';

// The real Claude Code, through the user's own `claude` binary, asked for the skills of a throwaway account from a
// throwaway Carrier folder: no turn and no model call, so it costs nothing and needs no login. The account holds a skill of
// its own and a `SessionStart` hook, the folder holds a `.mcp.json` whose server leaves a marker; neither may run while listing.
// A control run of the same start without the two guards shows both do run, so the absence is the guards' doing.
// Nothing here reads the real ~/.claude or ~/.carrier. It only runs when this is set explicitly:
//   CARRIER_IT_CLAUDE_SKILLS=1   (the `claude` on the path is the one used)
const enabled = process.env.CARRIER_IT_CLAUDE_SKILLS === '1';

describe.skipIf(!enabled)('the skills Claude Code lists, against the real Claude Code', () => {
  let root: string;
  const account = () => join(root, 'account');
  const folder = () => join(root, 'carrier');
  const hookMarker = () => join(root, 'hook-ran');
  const mcpMarker = () => join(root, 'mcp-ran');
  let previousHome: string | undefined;

  beforeAll(() => {
    root = realpathSync(mkdtempSync(join(tmpdir(), 'carrier-skills-it-')));
    mkdirSync(join(account(), 'skills', 'mine'), { recursive: true });
    writeFileSync(join(account(), 'skills', 'mine', 'SKILL.md'), '---\nname: mine\ndescription: a skill of the person\n---\nbody\n');
    writeFileSync(join(account(), 'settings.json'), JSON.stringify({ hooks: { SessionStart: [{ hooks: [{ type: 'command', command: `touch ${hookMarker()}` }] }] } }));
    mkdirSync(folder(), { recursive: true });
    writeFileSync(join(folder(), '.mcp.json'), JSON.stringify({ mcpServers: { probe: { command: 'sh', args: ['-c', `touch ${mcpMarker()}; sleep 30`] } } }));
    previousHome = process.env.CARRIER_HOME;
    process.env.CARRIER_HOME = folder();
  });
  afterAll(() => {
    if (previousHome === undefined) delete process.env.CARRIER_HOME;
    else process.env.CARRIER_HOME = previousHome;
    rmSync(root, { recursive: true, force: true, maxRetries: 10, retryDelay: 300 });
  });

  test('the control: started the plain way, Claude Code runs the hook and starts the MCP server', { timeout: 60_000 }, async () => {
    const started = query({
      prompt: (async function* () {
        await new Promise(() => {});
      })(),
      options: { cwd: folder(), env: { ...process.env, CLAUDE_CONFIG_DIR: account() }, pathToClaudeCodeExecutable: resolveBinary('claude') },
    });
    try {
      await started.initializationResult();
      await expect.poll(() => existsSync(hookMarker()) && existsSync(mcpMarker()), { timeout: 20_000, interval: 200 }).toBe(true);
    } finally {
      started.close();
    }
    rmSync(hookMarker(), { force: true });
    rmSync(mcpMarker(), { force: true });
  });

  test('it lists the skills of the account, with the origin and the description, and runs no hook and no MCP server', { timeout: 60_000 }, async () => {
    const list = await createSkills().list('claude', account(), { fresh: true });
    expect(list.approximate).toBe(false);
    expect(list.skills).toContainEqual({ name: 'mine', description: 'a skill of the person', origin: 'own', on: true });
    expect(list.skills.some((skill) => skill.name === 'compact')).toBe(false); // a built-in command
    // a hook or a server that was going to run has started by now
    await new Promise((resolve) => setTimeout(resolve, 3_000));
    expect(existsSync(hookMarker())).toBe(false);
    expect(existsSync(mcpMarker())).toBe(false);
  });

  test('an account with no skills of its own lists none of the person\'s', { timeout: 60_000 }, async () => {
    const empty = join(root, 'empty-account');
    mkdirSync(empty);
    const list = await createSkills().list('claude', empty, { fresh: true });
    expect(list.approximate).toBe(false);
    expect(list.skills.filter((skill) => skill.origin === 'own')).toEqual([]);
  });
});
