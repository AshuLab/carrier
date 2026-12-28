import { store } from '../../../src/client/base/store.ts';
import type { Power } from '../core/keep-awake/rules.ts';
import type { PermissionName, Permissions } from '../core/onboarding/onboarding.ts';
import type { PreferencesStore } from '../../../src/client/preferences/preferences.ts';
import type { TrayFace } from '../core/tray/icon.ts';
import type { TrayItem } from '../core/tray/item.ts';
import type { Delivered } from '../core/dictation/dictation.ts';
import type { DesktopBridge, DesktopItem, GlobalKey } from './desktop-bridge.ts';
import { askToNotify } from './notifications.ts';

/** Of a title the person or an agent wrote. */
const MOST_LABEL = 40;
const MOST_WORDS = 70;
/** A menu is as wide as its longest line. */
const cut = (text: string, most: number) => {
  const line = text.split(/\s+/).join(' ').trim();
  return line.length > most ? `${line.slice(0, most - 1).trimEnd()}…` : line;
};

/** Draws the tray, and only when it changed. A function cannot go to the app, so each item goes with a name, the same in every draw: a menu can be open while it changes. */
export function desktopTray({ send, onPick }: DesktopBridge) {
  const runs = new Map<string, () => void>();
  let drawn = '';
  const toSend = (items: TrayItem[]): DesktopItem[] =>
    items.map((item) => {
      if (item === 'line') return item;
      if ('heading' in item) return { heading: cut(item.heading, MOST_WORDS) };
      const { label, beside, detail, checked, items: under, run, key = label, ...rest } = item;
      if (run) runs.set(key, run);
      return {
        ...rest,
        label: cut(label, item.key ? MOST_LABEL : MOST_WORDS),
        ...(beside && { beside: cut(beside, MOST_WORDS) }),
        ...(detail && { detail: cut(detail, MOST_WORDS) }),
        ...(checked && { checked }),
        ...(under && { items: toSend(under) }),
        ...(run && { id: key }),
      };
    });
  onPick((id) => runs.get(id)?.());
  return (face: TrayFace, items: TrayItem[]) => {
    const command = { do: 'tray', face, items: toSend(items) } as const;
    const text = JSON.stringify(command);
    if (text === drawn) return;
    drawn = text;
    send(command);
  };
}

/** Gives the app the keys that work in any other one. `refused` are the ones it could not have, which do nothing. */
export function desktopKeys({ send, ask, onPick }: Pick<DesktopBridge, 'send' | 'ask' | 'onPick'>, runs: Record<GlobalKey, () => void> & { letGo?: () => void }) {
  const { state, set, subscribe } = store<{ refused: GlobalKey[] }>({ refused: [] });
  let given = '{}';
  onPick((id) => (id === 'keys/dictate/up' ? runs.letGo : Object.entries(runs).find(([key]) => id === `keys/${key}`)?.[1])?.());
  return {
    state,
    subscribe,
    give: async (keys: Partial<Record<GlobalKey, string>>, held?: 'dictate') => {
      const now = JSON.stringify(held ? { ...keys, held } : keys);
      if (now === given) return;
      given = now;
      send({ do: 'globalKeys', keys, ...(held && { held }) });
      const refused = await ask('refusedKeys');
      if (now === given) set({ refused });
    },
  };
}

/** Whether the person has the page in sight. A Mac tells when other windows cover it; elsewhere it counts while it is the one in front. */
export const pageSight = (mac: boolean) => ({
  isInSight: () => document.visibilityState === 'visible' && (mac || document.hasFocus()),
  watch: (changed: () => void) => {
    document.addEventListener('visibilitychange', changed);
    addEventListener('focus', changed);
    addEventListener('blur', changed);
  },
});

type Battery = EventTarget & { charging: boolean; level: number };
/** How the machine is powered, now and at each change. */
export async function watchPower(tell: (power: Power) => void): Promise<void> {
  const battery = await (navigator as Navigator & { getBattery?: () => Promise<Battery> }).getBattery?.();
  if (battery === undefined) return;
  const look = () => tell({ onBattery: battery.charging === false, percent: Math.round(battery.level * 100) });
  for (const change of ['chargingchange', 'levelchange']) battery.addEventListener(change, look);
  look();
}

const said = (allowed: boolean | undefined) => (allowed === undefined ? 'unknown' : allowed ? 'allowed' : 'denied');
/** What the system says of the app. Electron has no way to know whether macOS lets it notify. */
export const desktopPermissions = ({ mac, ask, send }: DesktopBridge): Permissions => ({
  look: async () => {
    if (mac === false) return { notifications: 'allowed' };
    const { microphone = 'unknown', accessibility, fullDiskAccess, screenRecording } = await ask('permissions');
    return { microphone, accessibility: said(accessibility), notifications: 'unknown', fullDiskAccess: said(fullDiskAccess), screenRecording: said(screenRecording) };
  },
  ask: (name) => (name === 'microphone' ? ask('microphone') : askToNotify()),
  ...(mac && {
    reset: () => send({ do: 'resetAccessibility' }),
    openSettings: (pane: PermissionName) => send({ do: 'openSettings', pane }),
  }),
});

const takesText = (field: Element | null) => field instanceof HTMLTextAreaElement || (field instanceof HTMLInputElement && ['text', 'search'].includes(field.type)) || (field instanceof HTMLElement && field.isContentEditable);
/** Puts a dictated text where the cursor is: in this page, or in the app in front. */
export async function deliver({ mac, send, ask }: Pick<DesktopBridge, 'mac' | 'send' | 'ask'>, text: string): Promise<Delivered> {
  if (document.hasFocus() && takesText(document.activeElement) && document.execCommand('insertText', false, text)) return 'pasted'; // the one way that leaves its undo
  if (mac) {
    send({ do: 'paste', text });
    return ask('pasted');
  }
  send({ do: 'copy', text });
  return 'copied';
}

/** The window lets what is behind it through as the person chose, or as the system says while they have not. */
export function followTranslucency({ send }: Pick<DesktopBridge, 'send'>, preferences: PreferencesStore) {
  const less = matchMedia('(prefers-reduced-transparency: reduce)');
  let said: boolean | undefined;
  const follow = () => {
    const on = preferences.state()['appearance.translucent'] ?? less.matches === false;
    if (on === said) return;
    said = on;
    document.documentElement.toggleAttribute('data-translucent', on);
    send({ do: 'translucent', on });
  };
  preferences.subscribe(follow);
  less.addEventListener('change', follow);
  follow();
}

/** The window's buttons follow the bar, which has no margin over it with no cards. */
export function followCards({ send }: Pick<DesktopBridge, 'send'>, preferences: PreferencesStore) {
  let said: boolean | undefined;
  const follow = () => {
    const on = preferences.state()['appearance.cards'];
    if (on !== said) send({ do: 'cards', on: (said = on) });
  };
  preferences.subscribe(follow);
  follow();
}
