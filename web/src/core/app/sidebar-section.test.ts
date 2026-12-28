import { expect, test } from 'vitest';
import { sectionOf } from './sidebar-section.ts';

test('each place unfolds its section, and the ones with none leave what is open', () => {
  const session = { sessionId: 'a' };
  expect(sectionOf({ view: 'fleet' }, 'sessions')).toBe('carrier');
  expect(sectionOf({ session }, 'carrier')).toBe('sessions');
  expect(sectionOf({ session }, 'archive')).toBe('archive');
  expect(sectionOf({}, 'snoozed')).toBe('sessions');
  expect(sectionOf({ view: 'usage' }, 'carrier')).toBe('carrier');
  expect(sectionOf({ view: 'archive' }, 'sessions')).toBe('archive');
});
