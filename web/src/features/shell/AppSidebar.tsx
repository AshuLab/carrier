import { ChartNoAxesColumnIcon, SettingsIcon } from '@/components/icons';
import { useEffect, useSyncExternalStore, type ComponentProps } from 'react';
import { Button } from '@/components/ui/button';
import { Sidebar, useSidebar } from '@/components/ui/sidebar';
import type { AllSessions } from '../../core/app/all-sessions.ts';
import { LOCAL } from '../../core/app/hosts.ts';
import { followSections, openSection } from '../../core/app/sidebar-section.ts';
import type { Calls } from '../../core/call/call.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { EpicActions } from '../../core/fleet/epics/actions.ts';
import type { Fleet } from '../../core/fleet/fleet.ts';
import type { Updates } from '../../core/updates/updates.ts';
import { CallBar } from '../call/CallBar.tsx';
import { FleetSection } from '../fleet/FleetSection.tsx';
import { AwaySections } from '../sessions/AwaySections.tsx';
import { SessionsSection } from '../sessions/SessionsSection.tsx';
import type { App } from '../sessions/useSessionDeeds.ts';
import { useUpdates } from '../useUpdates.ts';
import { UpdatePill } from './UpdatePill.tsx';
import { CarrierMark } from './CarrierMark.tsx';
import { HistoryButtons } from './HistoryButtons.tsx';
import { ToggleRoom } from './SidebarToggle.tsx';
import { SidebarResizer } from './SidebarResizer.tsx';

const locale = navigator.language;
type Props = App & { all: AllSessions; fleet: Fleet; epics: EpicActions; calls: Calls; updates?: Promise<Updates | undefined> } & Pick<ComponentProps<typeof Sidebar>, 'variant' | 'className'>;

/** Beside everything: the sessions and Fleet, one of them open, and at its foot Settings, the call and Usage. */
export function AppSidebar({ all, fleet, epics, calls, updates: found, variant, className, ...app }: Props) {
  const { where, preferences } = app;
  useSyncExternalStore(preferences.subscribe, preferences.state);
  const { view } = useSyncExternalStore(where.subscribe, where.state);
  useEffect(() => followSections(where, preferences), [where, preferences]);
  const { setOpenMobile } = useSidebar();
  useEffect(() => {
    const leaves = [where, where.settings].map((one) => one.subscribe(() => setOpenMobile(false))); // in a narrow window it covers the page
    return () => leaves.forEach((leave) => leave());
  }, [where, setOpenMobile]);
  const open = openSection(preferences);
  const setOpen = (section: typeof open) => preferences.set('sidebar.open', section);
  const go = (to: 'sessions' | 'fleet') => () => {
    setOpen(to === 'fleet' ? 'carrier' : 'sessions');
    where.show(to);
  };
  const updates = useUpdates(found);
  const isUsage = view === 'usage';
  return (
    <Sidebar variant={variant} className={className}>
      <div className="window-bar flex h-(--bar,3.25rem) pt-(--bar-top,0.5rem) shrink-0 items-center gap-2 pr-2"><ToggleRoom /><CarrierMark className="h-4" /><HistoryButtons where={where} />{updates && <div className="ml-auto"><UpdatePill updates={updates} /></div>}</div>
      <SessionsSection {...app} all={all} isOpen={open !== 'carrier'} press={go('sessions')} />
      {open !== 'carrier' && <AwaySections {...app} all={all} open={open} setOpen={setOpen} />}
      <FleetSection {...{ fleet, epics, where, preferences }} host={app.hosts.find(LOCAL)!} isOpen={open === 'carrier'} press={go('fleet')} />
      <div className="flex shrink-0 items-end gap-2 p-2">
        <Button variant="ghost" size="icon" aria-label={copy.sidebarSettings(locale)} title={copy.sidebarSettings(locale)} onClick={() => where.settings.show()}><SettingsIcon /></Button>
        <CallBar calls={calls} open={(sessionId) => where.open(LOCAL, { sessionId })} openSettings={() => where.settings.show('calls')} />
        <Button variant={isUsage ? 'secondary' : 'ghost'} size="icon" aria-label={copy.sidebarUsage(locale)} title={copy.sidebarUsage(locale)} aria-pressed={isUsage} onClick={() => (isUsage ? (where.hasBack() ? where.back() : where.write()) : where.show('usage'))}><ChartNoAxesColumnIcon /></Button>
      </div>
      <SidebarResizer preferences={preferences} />
    </Sidebar>
  );
}
