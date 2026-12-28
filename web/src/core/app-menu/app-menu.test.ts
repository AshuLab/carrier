import { expect, test } from 'vitest';
import { desktopCommand } from '../../../../desktop/src/bridge/messages.ts';
import { desktopPlatform } from '../preferences/capabilities.ts';
import { shortcutTable } from '../preferences/shortcuts.ts';
import { appMenus } from './app-menu.ts';

const menusWith = (keybindings: Record<string, string> = {}, facts = {}) => {
  const table = shortcutTable({ state: () => ({ keybindings }) as never, set: () => {} }, desktopPlatform(true, true));
  return appMenus({ locale: 'es', mac: true, comboFor: table.comboFor, offersScratch: true, canUpdate: false, ...facts });
};
const rowOf = ({ menus }: ReturnType<typeof menusWith>, id: string) => menus.flatMap(({ items }) => items).find((row) => typeof row === 'object' && row.id === id);

test('the menus carry the keys of the person, in the language of the page', () => {
  const made = menusWith({ palette: 'mod+k', back: '' });
  expect(made.menus.map(({ label }) => label)).toEqual(['Carrier', 'Archivo', 'Edición', 'Visualización', 'Conversación', 'Fleet', 'Ventana', 'Ayuda']);
  expect([rowOf(made, 'palette'), rowOf(made, 'back'), rowOf(made, 'settings')]).toMatchObject([{ keys: 'mod+k' }, { keys: undefined }, { keys: 'mod+,' }]);
});

test('a scratch session is offered where a host has them, and an update where the app gets its own', () => {
  expect(rowOf(menusWith(), 'newScratch')).toBeDefined();
  expect(menusWith().dock).toHaveLength(3);
  const without = menusWith({}, { offersScratch: false });
  expect([rowOf(without, 'newScratch'), without.dock.length]).toEqual([undefined, 2]);
  expect([rowOf(menusWith(), 'checkForUpdates'), rowOf(menusWith({}, { canUpdate: true }), 'checkForUpdates')]).toEqual([undefined, expect.anything()]);
});

test('the app takes them whole, and a role that is not on its list never', () => {
  expect([true, false].map((mac) => desktopCommand.safeParse({ do: 'menu', ...menusWith({}, { mac }) }).success)).toEqual([true, true]);
  expect(desktopCommand.safeParse({ do: 'menu', menus: [{ label: 'One', items: [{ label: 'x', role: 'toggleDevTools' }] }], dock: [] }).success).toBe(false);
});
