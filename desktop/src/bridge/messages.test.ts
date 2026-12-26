import { expect, test } from 'vitest';
import { desktopCommand, desktopQuestion } from './messages.ts';

const isTaken = (message: unknown) => desktopCommand.safeParse(message).success;

test('the page can ask only for what is on the list', () => {
  expect(isTaken({ do: 'hold', system: true, screen: false })).toBe(true);
  expect(isTaken({ do: 'tray', title: '1', tip: 'Carrier', items: ['line', { heading: 'Sessions' }, { label: 'More', items: [{ label: 'One', id: 'local/1' }] }, { label: 'Quit', role: 'quit' }] })).toBe(true);
  for (const wrong of [
    undefined, 'show', { do: 'run', command: 'ls' }, { do: 'hold', system: 'yes', screen: false }, { do: 'show', url: 'file:///' }, { do: 'openSettings', pane: 'file:///' },
    { do: 'badge', count: -1 }, { do: 'tray', title: '', tip: '', items: [{ label: 'One', role: 'delete' }] }, { do: 'tray', title: '', tip: '', items: Array(101).fill('line') },
  ]) expect(isTaken(wrong)).toBe(false);
  expect(desktopQuestion.safeParse('constructor').success).toBe(false);
});
