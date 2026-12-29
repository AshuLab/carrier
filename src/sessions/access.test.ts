import { mkdirSync, mkdtempSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { currentOptions, keptAccess, staysInside, withFree } from './access.ts';
import { FakeChatRunner, type FakeConversation } from './fake.ts';
import type { ChatEvent } from './runner.ts';

let dir: string;
beforeEach(() => void (dir = mkdtempSync(join(tmpdir(), 'access-'))));
afterEach(() => rmSync(dir, { recursive: true, force: true }));

const choices = [{ id: 'always', label: 'Always', allow: true, lasts: true as const }, { id: 'once', label: 'Once', allow: true }, { id: 'deny', label: 'Deny', allow: false }];
const steps = (current: string, ...ids: string[]) => (conversation: FakeConversation) => void (conversation.options = [{ id: 'permissionMode', label: 'Permission mode', values: ids.map((id) => ({ id, label: id })), current }]);

async function opened(options: Record<string, string>, setup?: (conversation: FakeConversation) => void) {
  const runner = new FakeChatRunner();
  if (setup) runner.setup = setup;
  const conversation = await withFree(runner).open({ folder: dir, options } as unknown as Parameters<FakeChatRunner['open']>[0]);
  const events: ChatEvent[] = [];
  conversation.onEvent((event) => void events.push(event));
  const inner = runner.conversations[0]!;
  const ask = (approvalId: string, more: object = {}) => inner.emit({ kind: 'approval', approvalId, tool: 'Bash', choices, ...more } as ChatEvent);
  const access = () => conversation.options.find((option) => option.id === 'permissionMode')!;
  return { runner, conversation, inner, events, ask, access };
}

test('free answers what the agent asks with the choice that does not last, and the person never sees it', async () => {
  const { runner, inner, events, ask, access } = await opened({ model: 'x', permissionMode: 'free' }, steps('plan', 'plan', 'default'));
  expect(runner.opened[0]!.options).toEqual({ model: 'x' }); // the agent has no such step
  expect(access()).toMatchObject({ current: 'free', values: [{ id: 'plan' }, { id: 'default' }, { id: 'free' }] });
  ask('a');
  expect(inner.answers).toMatchObject([{ approvalId: 'a', choiceId: 'once' }]);
  expect(events).toEqual([]);
});

test('free leaves to the person a plan, a question, and a request with no choice for this time only', async () => {
  const { inner, events, ask } = await opened({ permissionMode: 'free' });
  ask('plan', { tool: 'ExitPlanMode' });
  ask('question', { questions: [{ question: 'Which?', options: [] }] });
  ask('lasting', { choices: [choices[0], choices[2]] });
  expect(inner.answers).toEqual([]);
  expect(events.map((event) => (event as { approvalId: string }).approvalId)).toEqual(['plan', 'question', 'lasting']);
});

test('free gives way while the agent is in a step of its own, as its plan, and is left and taken by the person', async () => {
  const { conversation, inner, events, ask, access } = await opened({ permissionMode: 'free' }, steps('default', 'plan', 'default'));
  steps('plan', 'plan', 'default')(inner);
  expect(access().current).toBe('plan');
  ask('in plan');
  steps('default', 'plan', 'default')(inner);
  await conversation.setOption('permissionMode', 'default');
  expect(access().current).toBe('default');
  ask('asking');
  expect(inner.answers).toEqual([]);
  await conversation.setOption('permissionMode', 'free');
  ask('free');
  expect(inner.answers).toMatchObject([{ approvalId: 'free' }]);
  expect(events.filter((event) => event.kind === 'option')).toEqual([{ kind: 'option', id: 'permissionMode', value: 'default' }, { kind: 'option', id: 'permissionMode', value: 'free' }]);
});

test('a session that did not ask for free asks, and an agent with a free step of its own is left to it', async () => {
  const asking = await opened({});
  asking.ask('a');
  expect(asking.inner.answers).toEqual([]);
  expect(asking.access()).toMatchObject({ current: 'default', values: [{ id: 'default' }, { id: 'free' }] });
  const own = await opened({ permissionMode: 'free' }, steps('free', 'default', 'free'));
  expect(own.conversation).toBe(own.inner);
});

test('the options Codex had before the scale become a step of it, never a freer one than free was', () => {
  expect(currentOptions({ model: 'm', sandbox: 'read-only', approvalPolicy: 'never' })).toEqual({ model: 'm', permissionMode: 'plan' });
  expect(currentOptions({ approvalPolicy: 'on-request' })).toEqual({ permissionMode: 'auto' });
  expect(currentOptions({ sandbox: 'workspace-write' })).toEqual({ permissionMode: 'default' });
  expect(currentOptions({ model: 'm' })).toEqual({ model: 'm' });
  expect(['free', 'acceptEdits', 'auto', 'plan'].map((permissionMode) => keptAccess({ permissionMode }).permissionMode)).toEqual(['free', 'acceptEdits', 'default', 'default']);
});

test('a change stays inside the folder only when every path does, with its links followed', () => {
  const work = join(dir, 'work');
  mkdirSync(join(work, '.git'), { recursive: true });
  mkdirSync(join(dir, 'other'));
  writeFileSync(join(work, 'a.ts'), '');
  symlinkSync(join(dir, 'other'), join(work, 'out'));
  symlinkSync(join(dir, 'gone'), join(work, 'nowhere'));
  for (const paths of [['a.ts'], [join(work, 'a.ts')], ['new/deep/b.ts']]) expect(staysInside(work, paths), String(paths)).toBe(true);
  for (const paths of [[], [''], [undefined], ['../other/x'], ['a.ts', join(dir, 'other/x')], ['out/x'], ['nowhere'], ['.git/hooks/pre-commit'], ['.GIT/config'], ['.cursor/hooks.json'], ['sub/.gemini/settings.json'], ['.env'], ['~/x'], ['/etc/hosts']]) expect(staysInside(work, paths), String(paths)).toBe(false);
});
