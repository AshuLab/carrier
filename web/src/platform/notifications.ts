import type { Permissions } from '../core/onboarding/onboarding.ts';

// The notifications of a browser: with a tab open and the person's permission. Every tab of the page is one client: one of them tells, whichever is looked at.

export const mayNotify = () => 'Notification' in window && Notification.permission === 'granted';
/** The browser asks the person; it only does after a click of theirs. */
export const askToNotify = async () => 'Notification' in window && (await Notification.requestPermission()) === 'granted';

export function showNotice({ title, body }: { title: string; body: string }, { sound, open }: { sound: boolean; open?: () => void }): void {
  if (mayNotify() === false) return;
  const shown = new Notification(title, { body, silent: sound === false });
  shown.onclick = () => {
    window.focus();
    open?.();
  };
}

type Said = { tab: string; looking: boolean } | { count: number };

/** What the tabs say to each other. `start` runs in one of them at a time; when that one closes, in another. */
export function sharedTabs(start: () => void) {
  const tab = crypto.randomUUID();
  const channel = new BroadcastChannel('carrier.tabs');
  const looking = new Set<string>();
  /** A tab has no badge: the count goes in the title of all of them. */
  const showCount = (count: number) => void (document.title = count > 0 ? `(${count}) Carrier` : 'Carrier');
  const hear = (said: Said) => {
    if ('count' in said) showCount(said.count);
    else if (said.looking) looking.add(said.tab);
    else looking.delete(said.tab);
  };
  const say = (said: Said) => {
    hear(said);
    channel.postMessage(said);
  };
  const look = () => say({ tab, looking: document.visibilityState === 'visible' && document.hasFocus() });
  channel.onmessage = ({ data }: MessageEvent<Said>) => hear(data);
  for (const change of ['focus', 'blur', 'pageshow'] as const) addEventListener(change, look);
  document.addEventListener('visibilitychange', look);
  addEventListener('pagehide', () => say({ tab, looking: false }));
  look();
  void navigator.locks.request('carrier.notices', () => {
    start();
    return new Promise(() => {}); // held until the tab closes
  });
  return { inFront: () => looking.size > 0, badge: (count: number) => say({ count }) };
}

const answers = { granted: 'allowed', denied: 'denied', default: 'notAsked' } as const;
/** What the browser lets the page do; one it denied is changed in the browser. */
export const browserPermissions: Permissions = { look: async () => ('Notification' in window ? { notifications: answers[Notification.permission] } : {}), ask: askToNotify };
