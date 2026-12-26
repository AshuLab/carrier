import { expect, test, vi } from 'vitest';
import type { TrayItem } from '../core/tray/item.ts';
import { desktopTray } from './desktop.ts';
import type { DesktopBridge } from './desktop-bridge.ts';

test('a click in a menu that was open while it changed does what its line said', () => {
  let pick: (id: string) => void = () => {};
  const send = vi.fn<DesktopBridge['send']>();
  const draw = desktopTray({ mac: true, installed: false, send, ask: vi.fn(), pathOf: () => '', onPick: (listener) => (pick = listener) });
  const opened: string[] = [];
  const line = (id: string): TrayItem => ({ label: 'The same title', key: id, run: () => opened.push(id) });
  const show = (...items: TrayItem[]) => draw({ count: 0, dot: false, moves: false, awake: false, tip: '' }, items);

  show(line('one'), line('two'));
  show(line('one'), line('two')); // the same is not drawn again
  expect(send).toHaveBeenCalledTimes(1);
  show(line('two'), line('one'));
  expect(send).toHaveBeenCalledTimes(2);
  pick('one');
  pick('nobody');
  expect(opened).toEqual(['one']);
});
