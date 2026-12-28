import { expect, test } from 'vitest';
import type { PermissionRow } from '../onboarding/onboarding.ts';
import { readiness } from './readiness.ts';

const row = (name: PermissionRow['name'], is: PermissionRow['is']): PermissionRow => ({ name, is, offer: 'nothing' });
const ready = { state: { is: 'ready' as const } };

test('it is ready with what it needs', () => {
  expect(readiness({ permissions: [row('microphone', 'allowed'), row('accessibility', 'allowed'), row('notifications', 'denied')], isGlobal: true, model: ready })).toMatchObject({ attention: 0, isBlocked: false, items: [{ of: 'microphone' }, { of: 'accessibility' }, { of: 'model', is: 'ready' }] });
});

test('a microphone that is denied blocks it, and one not asked for does not', () => {
  expect(readiness({ permissions: [row('microphone', 'denied')], isGlobal: false, model: ready })).toMatchObject({ attention: 1, isBlocked: true });
  expect(readiness({ permissions: [row('microphone', 'notAsked')], isGlobal: false, model: ready })).toMatchObject({ attention: 0, isBlocked: false });
});

test('accessibility matters only when it dictates in any app', () => {
  const permissions = [row('accessibility', 'denied')];
  expect(readiness({ permissions, isGlobal: false }).attention).toBe(0);
  expect(readiness({ permissions, isGlobal: true })).toMatchObject({ attention: 1, isBlocked: false });
});

test('a model that is not on the disk is something to fix, and one on its way is not', () => {
  expect(readiness({ isGlobal: false, model: { state: { is: 'absent' } } }).attention).toBe(1);
  expect(readiness({ isGlobal: false, model: { state: { is: 'downloading', part: 0.4 } } }).attention).toBe(0);
});
