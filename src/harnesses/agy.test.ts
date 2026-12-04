import { readFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { expect, test } from 'vitest';
import type { AgentTask } from '../execution/agent-runner.ts';
import { buildPrompt } from '../prompts/build-prompt.ts';
import { buildAgyCommand, parseAgyLine } from './agy.ts';

const task: AgentTask = {
  executionId: 'exec-1',
  repo: 'AshuLab/carrier',
  epic: 3,
  stage: 'ship',
  profile: 'author-bot',
  harness: 'agy',
  model: 'gemini-3.8-flash-low',
  workspace: '/work/carrier/3',
  resultPath: '/root/orchestrator/results/exec-1.json',
  timeoutMs: null,
  context: { previousSummaries: [] },
};
const ctx = { binary: '/real/agy', githubToken: 'ghs_secret', baseEnv: { PATH: '/bin', HOME: '/h', GH_TOKEN: 'ghs_other' } };
const fixed = ['--output-format', 'stream-json', '--print-timeout', '0', '--model', 'gemini-3.8-flash-low', '--dangerously-skip-permissions', '--add-dir', '/root/orchestrator/results', '--log-file', join(tmpdir(), 'carrier-exec-exec-1.log')];

test('command: real binary, cwd in the workspace, stream-json, no prompts, the marker in the log path', () => {
  const command = buildAgyCommand(task, ctx);
  expect(command.bin).toBe('/real/agy');
  expect(command.cwd).toBe('/work/carrier/3');
  expect(command.args).toEqual(['-p', buildPrompt(task), ...fixed]);
  expect(command.args).not.toContain('--sandbox'); // opt-in, and Carrier needs the network
  expect(command.env).toMatchObject({ GH_TOKEN: 'ghs_secret', CARRIER_RESULT_PATH: task.resultPath });
});

test('an Antigravity command never gets a config folder variable', () => {
  const { env } = buildAgyCommand({ ...task, configDir: '/cfg/x' }, ctx);
  expect(env).not.toHaveProperty('CLAUDE_CONFIG_DIR');
  expect(env).not.toHaveProperty('CODEX_HOME');
});

test('resumeSession adds --conversation', () => {
  expect(buildAgyCommand({ ...task, resumeSession: 'c-9' }, ctx).args).toEqual(['-p', buildPrompt({ ...task, resumeSession: 'c-9' }), ...fixed, '--conversation', 'c-9']);
});

test('skills are invoked with a slash, like Claude Code (Codex uses $)', () => {
  expect(buildPrompt(task)).toContain('/ship');
  expect(buildPrompt(task)).not.toContain('$ship');
});

test('the conversation id comes from the first line, before the model is called', () => {
  expect(parseAgyLine('{"event":"init","conversation_id":"59371104-e7a2","init":{"model":"m"}}', 'stdout')).toEqual({ session: '59371104-e7a2' });
  expect(parseAgyLine('{"event":"step_update","step_update":{"conversation_id":"x"}}', 'stdout')).toBeUndefined();
  expect(parseAgyLine('not json', 'stdout')).toBeUndefined();
});

test('a lost conversation is only a stderr warning', () => {
  expect(parseAgyLine('warning: conversation "00000000-0000" not found', 'stdout')).toEqual({ sessionUnavailable: true });
  expect(parseAgyLine('{"event":"result","result":{"status":"ERROR","error":"interrupted"}}', 'stdout')).toEqual({ failure: { kind: 'api_error', detail: 'interrupted' } });
});

const login = 'Authentication required. Please visit the URL to log in:';
const timedOut = '{"event":"result","result":{"status":"ERROR","error":"authentication failed or timed out"}}';

test('the plain text "Authentication required" is not a signal on stdout, where a tool or the model can print it', () => {
  expect(parseAgyLine(login, 'stdout')).toBeUndefined();
  expect(parseAgyLine('{"event":"step_update","step_update":{"step_type":"tool","tool_info":{"output":"Authentication required"}}}', 'stdout')).toBeUndefined();
});

test('the plain text "Authentication required" on stderr is a signal that carries the line', () => {
  expect(parseAgyLine(`${login}  `, 'stderr')).toEqual({ authFailed: { detail: login } });
});

test('the structured result that says authentication failed or timed out is a signal on either stream, with its error as the detail', () => {
  for (const stream of ['stdout', 'stderr'] as const) expect(parseAgyLine(timedOut, stream)).toEqual({ authFailed: { detail: 'authentication failed or timed out' } });
});

test('a real recorded stream: only the init line is a signal and every line is JSON', () => {
  const lines = readFileSync(new URL('./agy-stream.fixture.jsonl', import.meta.url), 'utf8').trim().split('\n');
  const signals = lines.map((line) => parseAgyLine(line, 'stdout')).filter((signal) => signal !== undefined);
  expect(signals).toEqual([
    { session: '00000000-0000-4000-8000-000000000001' },
    { usage: { inputTokens: 53094, cachedInputTokens: 7013, cacheWriteTokens: 0, outputTokens: 797, reasoningTokens: 548, costUsd: null } },
  ]);
  const events = lines.map((line) => JSON.parse(line));
  expect(events[0].event).toBe('init');
  expect(events.at(-1)).toMatchObject({ event: 'result', result: { status: 'SUCCESS' } });
  // A tool step comes twice, ACTIVE with the call and DONE with the duration, and run_command carries its output.
  const done = events.filter((e) => e.step_update?.step_type === 'tool' && e.step_update.state === 'DONE');
  expect(done.map((e) => e.step_update.tool_name)).toEqual(['run_command', 'run_command', 'read_file', 'edit_file', 'run_command']);
  expect(done[1].step_update).toMatchObject({ duration_seconds: expect.any(Number), tool_info: { parameters: { CommandLine: 'ls /nonexistent' }, output: expect.stringContaining('exited with code 1') } });
});

test('the prompt carries the 401 rule only when the context has a forgeAgent', () => {
  const withAgent = buildAgyCommand(task, { ...ctx, forgeAgent: 'artanis-agent' });
  expect(withAgent.args).toContain(buildPrompt(task, { forgeAgent: 'artanis-agent' }));
  expect(withAgent.args.join('\n')).toContain('agent-forge gh artanis-agent <the same arguments>');
  expect(buildAgyCommand(task, ctx).args.join('\n')).not.toContain('agent-forge');
});

test('agy usage: tolerates a malformed, negative or non-finite result.usage and a result without one', () => {
  const result = (usage: unknown) => JSON.stringify({ event: 'result', result: { status: 'SUCCESS', usage } });
  expect(parseAgyLine(result({ input_tokens: -5, output_tokens: 'x', thinking_tokens: null, cache_read_tokens: 3 }), 'stdout')?.usage).toMatchObject({ inputTokens: 0, outputTokens: 0, reasoningTokens: 0, cachedInputTokens: 3 });
  expect(parseAgyLine(result('nope'), 'stdout')).toBeUndefined();
  expect(parseAgyLine(result(undefined), 'stdout')).toBeUndefined();
});

const errorResult = (error: string) => JSON.stringify({ event: 'result', result: { status: 'ERROR', error } });

// Inferred from the changelog and the binary, not captured: replace it with a real capture (docs/research/agent-usage-limit-signals.md).
test('parseAgyLine reads the ERROR result of the usage-limit fixture as usage_limit, with the error text as detail', () => {
  const lines = readFileSync(new URL('./agy-usage-limit.fixture.jsonl', import.meta.url), 'utf8').trim().split('\n');
  const signals = lines.map((line) => parseAgyLine(line, 'stdout')).filter((signal) => signal !== undefined);
  const zero = { inputTokens: 0, cachedInputTokens: 0, cacheWriteTokens: 0, outputTokens: 0, reasoningTokens: 0, costUsd: null };
  expect(signals).toEqual([{ session: '00000000-0000-4000-8000-000000000001' }, { failure: { kind: 'usage_limit', detail: 'Your AI credits balance is too low to continue.' }, usage: zero }]);
});

test('parseAgyLine reads each quota text as usage_limit and any other ERROR result as api_error', () => {
  for (const error of ['Your AI credits balance is too low to continue.', 'individual quota reached', 'You have exhausted your quota for this model']) {
    expect(parseAgyLine(errorResult(error), 'stdout')).toEqual({ failure: { kind: 'usage_limit', detail: error } });
  }
  expect(parseAgyLine(errorResult('model overloaded'), 'stdout')).toEqual({ failure: { kind: 'api_error', detail: 'model overloaded' } });
  expect(parseAgyLine('{"event":"result","result":{"status":"ERROR"}}', 'stdout')).toEqual({ failure: { kind: 'api_error', detail: 'the run ended: ERROR' } });
  expect(parseAgyLine('{"event":"result","result":{"status":"SUCCESS","error":"AI credits balance is too low"}}', 'stdout')).toBeUndefined();
});

test('an effort is passed as --effort, and without one nothing is added', () => {
  const plain = buildAgyCommand(task, ctx);
  expect(plain.args).not.toContain('--effort');
  const args = buildAgyCommand({ ...task, effort: 'max' }, ctx).args;
  expect(args.filter((_, i) => args[i] !== '--effort' && args[i - 1] !== '--effort')).toEqual(plain.args);
  expect(args[args.indexOf('--effort') + 1]).toBe('max');
});

test('an engine Antigravity run gets no sessions MCP configuration in its arguments or environment', () => {
  const { args, env } = buildAgyCommand(task, ctx);
  expect(`${args.join('\n')}\n${Object.entries(env).flat().join('\n')}`).not.toMatch(/carrier-sessions|mcp_servers|mcp-config/i);
});
