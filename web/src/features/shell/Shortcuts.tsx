import { flushSync } from 'react-dom';
import { useEffect, useMemo, useState, useSyncExternalStore } from 'react';
import { appCommands, type Commands, type Confirm } from '../../core/app/commands.ts';
import { shortcutTable } from '../../core/preferences/shortcuts.ts';
import { stopsWords } from '../sessions/loss-words.ts';
import { Palette, type PaletteProps } from './Palette.tsx';
import { QuickOpen } from './QuickOpen.tsx';

/** The keys of the page, and the two boxes they open. */
export function Shortcuts(props: Omit<PaletteProps, 'commands' | 'close'>) {
  const { hosts, all, fleet, epics, where, preferences, platform, goTo } = props;
  const [open, setOpen] = useState<'palette' | 'quickOpen'>();
  const { hostId, session } = useSyncExternalStore(where.subscribe, where.state);
  const commands = useMemo<Commands>(() => {
    const confirmed: Confirm = (what) => confirm('stops' in what ? stopsWords(what.stops) : `This stops ${what.stopsEpics} running epics.`);
    return {
      ...appCommands({ hosts, all, fleet, epics, where, preferences }, confirmed, (words) => void navigator.clipboard.writeText(words)),
      sessions: () => goTo('sessions'),
      carrier: () => goTo('carrier'),
      archive: () => goTo('archive'),
      search: () => goTo('search'),
      focusBox: () => goTo('message'),
      palette: () => setOpen((now) => (now === 'palette' ? undefined : 'palette')),
      quickOpen: () => where.state().session && setOpen('quickOpen'),
    };
  }, [hosts, all, fleet, epics, where, preferences, goTo]);
  useEffect(() => {
    const table = shortcutTable(preferences, platform);
    const press = (event: KeyboardEvent) => {
      const command = table.commandOf(event);
      if (command === undefined || commands[command] === undefined) return;
      event.preventDefault();
      if (open === undefined || command === 'palette') commands[command]();
    };
    addEventListener('keydown', press);
    return () => removeEventListener('keydown', press);
  }, [commands, open, preferences, platform]);
  const close = () => flushSync(() => setOpen(undefined)); // the box is gone, and the keyboard back, before what was picked runs
  if (open === 'palette') return <Palette {...props} commands={commands} close={close} />;
  const files = session && hosts.find(hostId)?.conversations.find(session.sessionId)?.files;
  return open === 'quickOpen' && files ? <QuickOpen files={files} close={close} /> : null;
}
