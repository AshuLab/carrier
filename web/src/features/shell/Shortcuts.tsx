import { useEffect, useMemo, useState, useSyncExternalStore } from 'react';
import { appCommands, type Commands } from '../../core/app/commands.ts';
import { shortcutTable } from '../../core/preferences/shortcuts.ts';
import { Palette, type PaletteProps } from './Palette.tsx';
import { QuickOpen } from './QuickOpen.tsx';

/** The keys of the page, and the two boxes they open. */
export function Shortcuts(props: Omit<PaletteProps, 'commands' | 'close'>) {
  const { hosts, all, fleet, where, preferences, platform, goTo } = props;
  const [open, setOpen] = useState<'palette' | 'quickOpen'>();
  const { hostId, session } = useSyncExternalStore(where.subscribe, where.state);
  const commands = useMemo<Commands>(() => {
    const confirmed = (what: { stops: string[] } | { stopsEpics: number }) => confirm('stops' in what ? `This stops ${what.stops.join(', ')}.` : `This stops ${what.stopsEpics} running epics.`);
    return {
      ...appCommands({ hosts, all, fleet, where, preferences }, confirmed),
      sessions: () => goTo('sessions'), carrier: () => goTo('carrier'), archive: () => goTo('archive'), search: () => goTo('search'), focusBox: () => goTo('message'),
      palette: () => setOpen((now) => (now === 'palette' ? undefined : 'palette')),
      quickOpen: () => where.state().session && setOpen('quickOpen'),
      copyAnswer: () => {
        const { hostId: at, session: shown } = where.state();
        const events = hosts.find(at)?.conversations.find(shown?.sessionId ?? '')?.conversation.state().events;
        const answer = events?.findLast((event) => event.kind === 'assistant' && event.parentCallId === undefined);
        if (answer?.kind === 'assistant') void navigator.clipboard.writeText(answer.text);
      },
    };
  }, [hosts, all, fleet, where, preferences, goTo]);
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
  const close = () => setOpen(undefined);
  if (open === 'palette') return <Palette {...props} commands={commands} close={close} />;
  const files = session && hosts.find(hostId)?.conversations.find(session.sessionId)?.files;
  return open === 'quickOpen' && files ? <QuickOpen files={files} close={close} /> : null;
}
