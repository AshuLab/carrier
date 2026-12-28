import { existsSync, mkdtempSync, readFileSync, realpathSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { describe, expect, onTestFinished, test } from 'vitest';
import { acpAgents, acpChatRunner } from './acp.ts';
import type { ChatEvent } from './runner.ts';

// The real CLI of each agent of the table, through the user's own binary and login, in a temporary folder: a turn that asks before a command, and a resume that remembers it.
// Each spends a few short turns of its account and leaves a conversation in the agent's own history. It only runs when this is set explicitly:
//   CARRIER_IT_ACP_CHAT=opencode,copilot,kilo,goose,qwen   (optional: CARRIER_IT_ACP_OPENCODE, _COPILOT, _KILO, _GOOSE or _QWEN=<path to the binary>, else the one on the path; CARRIER_IT_ACP_MODEL=<model of OpenCode>)
const asked = (process.env.CARRIER_IT_ACP_CHAT ?? '').split(',');

describe.concurrent.each(Object.values(acpAgents))('$harness against the real CLI', (agent) => {
  test.skipIf(!asked.includes(agent.harness))('asks before it runs a command, follows the instructions and remembers after a resume', { timeout: 120_000 }, async () => {
    const folder = realpathSync(mkdtempSync(join(tmpdir(), 'carrier-acp-it-')));
    onTestFinished(() => rmSync(folder, { recursive: true, force: true }));
    const model = agent.harness === 'opencode' ? process.env.CARRIER_IT_ACP_MODEL : undefined;
    const open = async (resume?: string) => {
      const conversation = await acpChatRunner(agent).open({ folder, env: process.env, command: process.env[`CARRIER_IT_ACP_${agent.harness.toUpperCase()}`], instructions: 'When asked for the codeword, answer exactly PAPAYA77.', ...(model && { options: { model } }), ...(resume && { resume }) });
      onTestFinished(() => conversation.close());
      const events: ChatEvent[] = [];
      conversation.onEvent((event) => {
        events.push(event);
        if (event.kind === 'approval') queueMicrotask(() => conversation.answer(event.approvalId, event.choices.find((c) => c.allow)!.id));
      });
      const ask = async (message: string) => {
        events.length = 0;
        conversation.send(message);
        await expect.poll(() => events.find((e) => e.kind === 'turn_end'), { timeout: 50_000 }).toBeDefined();
        return events.filter((e) => e.kind === 'assistant').map((e) => e.text).join('\n');
      };
      return { conversation, events, ask };
    };
    const first = await open();
    expect(first.conversation.options.find((o) => o.id === 'permissionMode')?.current).toBe('default');
    const said = await first.ask('Run the shell command `echo hola > a.txt`. Then tell me the codeword.');
    expect(first.events.some((e) => e.kind === 'approval')).toBe(true);
    expect(first.events.find((e) => e.kind === 'tool_start' && e.tool === 'Bash')).toMatchObject({ arg: expect.stringContaining('hola') });
    expect(first.events.at(-1)).toMatchObject({ kind: 'turn_end', outcome: 'ok' });
    expect(said).toContain('PAPAYA77');
    expect(existsSync(join(folder, 'a.txt')) && readFileSync(join(folder, 'a.txt'), 'utf8')).toContain('hola');
    const id = first.conversation.nativeId!;
    await first.conversation.close();
    expect(await (await open(id)).ask('Which word did the command write? Reply with the word only.')).toMatch(/hola/i);
  });
});
