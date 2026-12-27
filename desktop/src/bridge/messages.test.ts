import { expect, test } from 'vitest';
import { desktopCommand, desktopQuestion } from './messages.ts';

const isTaken = (message: unknown) => desktopCommand.safeParse(message).success;

const face = { count: 1, dot: true, moves: true, awake: false, tip: '1 epic running' };

test('the page can ask only for what is on the list', () => {
  expect(isTaken({ do: 'hold', system: true, screen: false })).toBe(true);
  expect(isTaken({ do: 'tray', face, items: ['line', { heading: 'Sessions' }, { label: 'Settings…', icon: 'settings', beside: 'app', keys: 'CommandOrControl+,', id: 'settings' }, { label: 'More', items: [{ label: 'One', id: 'local/1' }] }, { label: 'Quit', role: 'quit' }] })).toBe(true);
  expect([{}, { keepAwake: 'mod+alt+k' }, { keepAwake: 'ctrl+shift+arrowup' }, { dictate: 'alt+shift+space', mute: 'alt+shift+m' }].map((keys) => isTaken({ do: 'globalKeys', keys }))).toEqual([true, true, true, true]);
  expect(isTaken({ do: 'float', at: 'topLeft', spot: '0.5,top,3', width: 300, height: 80 })).toBe(true);
  expect(isTaken({ do: 'globalKeys', keys: { cancelDictation: 'escape' } })).toBe(true);
  expect([{ do: 'translucent', on: true }, { do: 'paste', text: 'hola' }, { do: 'globalKeys', keys: {}, held: 'dictate' }, { do: 'openSettings', pane: 'accessibility' }].map(isTaken)).toEqual([true, true, true, true]);
  for (const wrong of [
    { do: 'float', at: 'middle', width: 300, height: 80 }, { do: 'float', at: 'top', width: 0, height: 80 }, { do: 'globalKeys', keys: { cancelDictation: 'mod+k' } },
    ...['k', 'shift+k', 'mod', 'mod+escape', 'mod+k+j'].map((keepAwake) => ({ do: 'globalKeys', keys: { keepAwake } })), { do: 'globalKeys', keys: { other: 'mod+k' } },
    undefined, 'show', { do: 'run', command: 'ls' }, { do: 'hold', system: 'yes', screen: false }, { do: 'show', url: 'file:///' }, { do: 'openSettings', pane: 'file:///' }, { do: 'globalKeys', keys: {}, held: 'call' },
    { do: 'badge', count: -1 }, ...[{ role: 'delete' }, { icon: 'constructor' }, { keys: 'CommandOrControl+W' }].map((wrong) => ({ do: 'tray', face, items: [{ label: 'One', ...wrong }] })), { do: 'tray', face, items: Array(101).fill('line') },
  ]) expect(isTaken(wrong)).toBe(false);
  expect(desktopQuestion.safeParse('constructor').success).toBe(false);
});
