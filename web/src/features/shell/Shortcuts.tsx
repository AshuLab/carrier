import { flushSync } from 'react-dom';
import { useCallback, useEffect, useMemo, useRef, useState, useSyncExternalStore } from 'react';
import { appCommands, type Commands, type Confirm } from '../../core/app/commands.ts';
import type { CommandBus } from '../../core/app/command-bus.ts';
import { shortcutTable } from '../../core/preferences/shortcuts.ts';
import { useAsk } from '@/components/Ask';
import { useSidebar } from '@/components/ui/sidebar';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { askToStop } from '../fleet/stop-words.ts';
import { titleOf } from '../sessions/session-words.ts';
import { Palette, type PaletteProps } from './Palette.tsx';
import { QuickOpen } from './QuickOpen.tsx';

/** The keys of the page, and the two boxes they open. */
export function Shortcuts({ bus, ...props }: Omit<PaletteProps, 'commands' | 'close'> & { bus: CommandBus }) {
  const { hosts, all, fleet, epics, where, preferences, platform, goTo } = props;
  const ask = useAsk();
  const { toggleSidebar } = useSidebar();
  const [open, setOpen] = useState<'palette' | 'quickOpen'>();
  const before = useRef<Element>(null);
  const show = useCallback((box: 'palette' | 'quickOpen') => {
    before.current = document.activeElement;
    setOpen(box);
  }, []);
  // the box is gone, and the keyboard where it was, before what was picked runs
  const close = useCallback(() => {
    flushSync(() => setOpen(undefined));
    if (before.current instanceof HTMLElement) before.current.focus();
  }, []);
  const { hostId, session } = useSyncExternalStore(where.subscribe, where.state);
  const commands = useMemo<Commands>(() => {
    const confirmed: Confirm = {
      archive: async (stops) => {
        const locale = navigator.language;
        const { hostId: at, session: looked } = where.state();
        const title = titleOf(hosts.find(at)?.sessions.find(looked?.sessionId ?? '') ?? { title: null });
        return (await ask({ title: copy.archiveStopsTitle(locale, { title }), detail: copy.archiveStopsMessage(locale, { names: stops.join(', ') }), action: copy.sessionArchive(locale) })) !== undefined;
      },
      stopFleet: (what) => askToStop(ask, what),
    };
    return {
      ...appCommands({ hosts, all, fleet, epics, where, preferences }, confirmed, (words) => void navigator.clipboard.writeText(words)),
      sessions: () => goTo('sessions'),
      carrier: () => goTo('carrier'),
      archive: () => goTo('archive'),
      search: () => goTo('search'),
      focusBox: () => goTo('message'),
      settings: () => goTo('settings'),
      saveDraft: () => goTo('put-aside'),
      inspector: () => goTo('panel-switch'),
      sidebar: toggleSidebar,
      palette: () => show('palette'),
      quickOpen: () => where.state().session && show('quickOpen'),
    };
  }, [hosts, all, fleet, epics, where, preferences, goTo, ask, show, toggleSidebar]);
  useEffect(() => bus.offer(commands), [bus, commands]);
  useEffect(() => {
    const table = shortcutTable(preferences, platform);
    const press = (event: KeyboardEvent) => {
      const command = table.commandOf(event);
      if (command === undefined || commands[command] === undefined) return;
      event.preventDefault();
      if (open === undefined) commands[command]();
      else if (command === 'palette') close();
    };
    addEventListener('keydown', press);
    return () => removeEventListener('keydown', press);
  }, [commands, open, close, preferences, platform]);
  if (open === 'palette') return <Palette {...props} commands={commands} close={close} />;
  const files = session && hosts.find(hostId)?.conversations.find(session.sessionId)?.files;
  return open === 'quickOpen' && files ? <QuickOpen files={files} close={close} /> : null;
}
