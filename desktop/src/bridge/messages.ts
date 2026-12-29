import { z } from 'zod';
import type { TrayIcon } from '../../../web/src/core/tray/item.ts';
import type { AppMenuRow, DesktopCommand, DesktopItem } from '../../../web/src/platform/desktop-bridge.ts';
import { globalCombo } from '../system/accelerator.ts';
import { symbols } from '../system/symbols.ts';

// Everything the page can ask of the app, checked here: what is not on the list does not exist.

const words = z.string().max(300);
const combo = z.string().regex(globalCombo).optional();
const item: z.ZodType<DesktopItem> = z.lazy(() =>
  z.union([
    z.literal('line'),
    z.strictObject({ heading: words }),
    z.strictObject({
      label: words,
      icon: z.enum(Object.keys(symbols) as TrayIcon[]).optional(),
      beside: words.optional(),
      detail: words.optional(),
      checked: z.boolean().optional(),
      items: z.array(item).max(50).optional(),
      keys: z.enum(['CommandOrControl+O', 'CommandOrControl+,', 'CommandOrControl+Q']).optional(),
      id: z.string().max(1000).optional(),
      role: z.enum(['open', 'about', 'quit']).optional(),
    }),
  ]),
);
const menuRows: z.ZodType<AppMenuRow[]> = z.array(z.union([
  z.literal('line'),
  z.strictObject({
    label: words,
    keys: combo.catch(undefined), // one that cannot be a menu's leaves the item without keys
    role: z.enum(['about', 'services', 'hide', 'hideOthers', 'unhide', 'quit', 'close', 'undo', 'redo', 'cut', 'copy', 'paste', 'selectAll', 'zoomIn', 'zoomOut', 'resetZoom', 'togglefullscreen', 'minimize', 'zoom', 'front']).optional(),
    id: z.string().max(100).optional(),
  }),
])).max(50);
export const desktopCommand: z.ZodType<DesktopCommand> = z.discriminatedUnion('do', [
  z.strictObject({ do: z.literal('show') }),
  z.strictObject({ do: z.literal('copy'), text: z.string().max(100_000) }),
  z.strictObject({ do: z.literal('paste'), text: z.string().max(100_000) }),
  z.strictObject({ do: z.literal('badge'), count: z.int().min(0).max(100_000) }),
  z.strictObject({ do: z.literal('hold'), system: z.boolean(), screen: z.boolean() }),
  z.strictObject({ do: z.literal('tray'), face: z.strictObject({ count: z.int().min(0).max(1000), dot: z.boolean(), moves: z.boolean(), awake: z.boolean(), tip: words }), items: z.array(item).max(100) }),
  z.strictObject({ do: z.literal('menu'), menus: z.array(z.strictObject({ label: words, role: z.enum(['window', 'help']).optional(), items: menuRows })).max(12), dock: menuRows }),
  z.strictObject({ do: z.literal('globalKeys'), keys: z.strictObject({ keepAwake: combo, call: combo, mute: combo, hangUp: combo, dictate: combo, cancelDictation: z.literal('escape').optional() }), held: z.literal('dictate').optional() }),
  z.strictObject({ do: z.literal('openAtLogin'), on: z.boolean() }),
  z.strictObject({ do: z.literal('openSettings'), pane: z.enum(['microphone', 'accessibility', 'notifications', 'fullDiskAccess', 'screenRecording', 'sharing']) }),
  z.strictObject({ do: z.literal('resetAccessibility') }),
  z.strictObject({ do: z.literal('float'), at: z.enum(['top', 'bottom', 'topLeft', 'topRight', 'bottomLeft', 'bottomRight']), spot: z.string().max(100).optional(), width: z.int().min(1).max(2000), height: z.int().min(1).max(2000) }),
  z.strictObject({ do: z.literal('translucent'), on: z.boolean() }),
  z.strictObject({ do: z.literal('cards'), on: z.boolean() }),
  z.strictObject({ do: z.literal('saved') }),
  z.strictObject({ do: z.literal('update'), step: z.enum(['check', 'download', 'install']) }),
]);
export const desktopQuestion = z.enum(['openAtLogin', 'accent', 'refusedKeys', 'permissions', 'microphone', 'pasted', 'floatingSpot', 'update']);
