// The notifications of a browser: with a tab open and the person's permission.

export const mayNotify = () => 'Notification' in window && Notification.permission === 'granted';
/** The browser asks the person; it only does after a click of theirs. */
export const askToNotify = async () => 'Notification' in window && (await Notification.requestPermission()) === 'granted';

export function showNotice({ title, body }: { title: string; body: string }, { sound }: { sound: boolean }): void {
  if (mayNotify() === false) return;
  const shown = new Notification(title, { body, silent: sound === false });
  shown.onclick = () => window.focus();
}

/** A tab has no badge: the count goes in its title. */
export const showCount = (count: number) => void (document.title = count > 0 ? `(${count}) Carrier` : 'Carrier');
