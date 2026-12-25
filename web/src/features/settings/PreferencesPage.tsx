import { useState, useSyncExternalStore } from 'react';
import { noticeKinds } from '../../core/notifications/notices.ts';
import { settingsPages, type Platform } from '../../core/preferences/platform.ts';
import type { PreferencesStore } from '../../core/preferences/preferences.ts';
import { shortcutCommands, shortcutTable } from '../../core/preferences/shortcuts.ts';
import { askToNotify, mayNotify } from '../../platform/notifications.ts';

const switches = [...Object.values(noticeKinds).map((kind) => kind.switch), 'notify.sound', 'notify.onlyWhenAway', 'notify.quiet', 'notify.dockBadge'] as const;

/** What this client keeps for itself, with no design yet. */
export function PreferencesPage({ store, platform }: { store: PreferencesStore; platform: Platform }) {
  const preferences = useSyncExternalStore(store.subscribe, store.state);
  const [allowed, setAllowed] = useState(mayNotify);
  const shortcuts = shortcutTable(store, platform);
  return (
    <section aria-label="Preferences">
      <h2>Preferences</h2>
      <p>Pages: {settingsPages(platform).join(', ')}</p>
      {allowed || <button onClick={() => void askToNotify().then(setAllowed)}>Allow notifications</button>}
      {switches.map((name) => (
        <label key={name}>
          <input type="checkbox" checked={preferences[name]} onChange={({ target }) => store.set(name, target.checked)} /> {name}
        </label>
      ))}
      <button onClick={() => store.reset('notifications')}>Reset notifications</button>
      <ul>
        {shortcutCommands.map((command) => (
          <li key={command}>
            {command}: {shortcuts.comboFor(command) ?? 'none'} {shortcuts.works(command) || '(the browser keeps it)'}
          </li>
        ))}
      </ul>
    </section>
  );
}
