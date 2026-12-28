import { expect, test } from 'vitest';
import type { ChatOption } from '../../../../src/client/connection/protocol.ts';
import { agentMenu, riskOf, runsOnLocalModel } from './agent-menu.ts';

const option = (id: string, current: string, ...values: string[]): ChatOption => ({ id, label: id, current, values: values.map((value) => ({ id: value, label: value })) });

test('the access goes from the most careful to the freest, with what it does not know at the end', () => {
  const { model, reasoning, access, others } = agentMenu([option('fast', 'off', 'on', 'off'), option('permissionMode', 'default', 'dontAsk', 'new', 'default', 'plan'), option('model', 'a', 'a'), option('effort', '')]);
  expect(access[0]!.values.map(({ id }) => id)).toEqual(['dontAsk', 'plan', 'default', 'new']);
  expect([model?.id, reasoning, others.map(({ id }) => id)]).toEqual(['model', undefined, ['fast']]);
});

test('the button says only an access that is freer than the usual one', () => {
  const freer = (current: string) => agentMenu([option('permissionMode', current, 'free', 'plan', 'default', 'auto')]).freer;
  expect([freer('plan'), freer('default'), freer('gone')]).toEqual([undefined, undefined, undefined]);
  expect(freer('auto')).toMatchObject({ option: 'permissionMode', value: { id: 'auto' } });
  expect(freer('free')).toMatchObject({ option: 'permissionMode', value: { id: 'free' } });
});

test('the risk goes up with the place, and one of two is never the highest', () => {
  expect([0, 1, 2, 3, 4].map((at) => riskOf(at, 5))).toEqual(['low', 'low', 'medium', 'high', 'high']);
  expect([riskOf(0, 2), riskOf(1, 2), riskOf(0, 1)]).toEqual(['low', 'medium', 'low']);
});

test('a model is of this machine when its host says so', () => {
  const model = (current: string): ChatOption => ({ id: 'model', label: 'Model', current, values: [{ id: 'opus', label: 'Opus' }, { id: 'ollama:qwen3', label: 'qwen3', local: true }] });
  expect([runsOnLocalModel([model('ollama:qwen3')]), runsOnLocalModel([model('opus')]), runsOnLocalModel([])]).toEqual([true, false, false]);
});
