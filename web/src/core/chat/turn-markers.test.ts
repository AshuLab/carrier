import { expect, test } from 'vitest';
import type { FeedRow } from './feed/rows.ts';
import { turnMarkers } from './turn-markers.ts';

test('a turn is what the person asked, how its answer begins and all its rows', () => {
  const rows = [
    { row: 'agent', id: 'e0', text: 'before' }, { row: 'user', id: 'e1', event: { text: `One\n${'x'.repeat(100)}` } }, { row: 'agent', id: 'e2', text: 'First' }, { row: 'agent', id: 'e3', text: 'Second' }, { row: 'user', id: 'e4', event: { text: 'Two' } },
  ] as FeedRow[];
  expect(turnMarkers(rows)).toEqual([{ id: 'e1', title: `One ${'x'.repeat(86)}…`, preview: 'First', rows: ['e1', 'e2', 'e3'] }, { id: 'e4', title: 'Two', preview: '', rows: ['e4'] }]);
});
