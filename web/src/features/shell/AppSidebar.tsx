import { AlarmClockIcon, ArchiveIcon, ChartNoAxesColumnIcon, PhoneIcon, SettingsIcon, WorkflowIcon } from 'lucide-react';
import { useSyncExternalStore } from 'react';
import { Sidebar, SidebarFooter, SidebarMenu, SidebarMenuBadge, SidebarMenuButton, SidebarMenuItem } from '@/components/ui/sidebar';
import type { AllSessions } from '../../core/app/all-sessions.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { counts } from '../../core/sessions/lists.ts';
import { SidebarSessions } from '../sessions/SidebarSessions.tsx';
import type { App } from '../sessions/useSessionDeeds.ts';
import { CarrierMark } from './CarrierMark.tsx';
import { SidebarResizer } from './SidebarResizer.tsx';

const locale = navigator.language;
const pages = [
  { view: 'snoozed', words: copy.snoozedTitle(locale), Icon: AlarmClockIcon },
  { view: 'archive', words: copy.archiveTitle(locale), Icon: ArchiveIcon },
  { view: 'fleet', words: copy.fleetName(locale), Icon: WorkflowIcon },
  { view: 'call', words: copy.callsCall(locale), Icon: PhoneIcon },
  { view: 'usage', words: copy.sidebarUsage(locale), Icon: ChartNoAxesColumnIcon },
  { view: 'settings', words: copy.sidebarSettings(locale), Icon: SettingsIcon },
] as const;

/** Beside everything: the sessions, and at its foot the other pages. */
export function AppSidebar(props: App & { all: AllSessions }) {
  const { all, where, preferences } = props;
  const { view: open } = useSyncExternalStore(where.subscribe, where.state);
  const { snoozed, archived } = counts(useSyncExternalStore(all.subscribe, all.state).rows);
  const numbers: Partial<Record<string, number>> = { snoozed, archive: archived };
  return (
    <Sidebar>
      <div className="window-bar flex h-13 shrink-0 items-center px-4 inset-window:pl-22"><CarrierMark className="h-4" /></div>
      <SidebarSessions {...props} />
      <SidebarFooter className="border-t">
        <SidebarMenu>
          {pages.map(({ view, words, Icon }) => (
            <SidebarMenuItem key={view}>
              <SidebarMenuButton size="sm" isActive={open === view} aria-current={open === view ? 'page' : undefined} onClick={() => where.show(view)}><Icon />{words}</SidebarMenuButton>
              {numbers[view] ? <SidebarMenuBadge>{numbers[view]}</SidebarMenuBadge> : null}
            </SidebarMenuItem>
          ))}
        </SidebarMenu>
      </SidebarFooter>
      <SidebarResizer preferences={preferences} />
    </Sidebar>
  );
}
