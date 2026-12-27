import { useSyncExternalStore } from 'react';
import { SidebarGroup, SidebarGroupContent, SidebarGroupLabel, SidebarMenu } from '@/components/ui/sidebar';
import type { AllSessionsState } from '../../core/app/all-sessions.ts';
import type { SessionGroup } from '../../core/sessions/groups.ts';
import { keyOf, type SessionRow } from '../../core/sessions/rows.ts';
import { groupTitle } from './session-words.ts';
import { SidebarRow } from './SidebarRow.tsx';
import { useSessionDeeds, type App } from './useSessionDeeds.ts';

type Props = App & { listed: AllSessionsState; groups: SessionGroup[]; /** The groups are not the projects. */ showsProject?: boolean; filterBy?(row: SessionRow): void };

/** Sessions in the sidebar, under the name of each group. */
export function SidebarGroups({ listed, groups, showsProject = false, filterBy, ...app }: Props) {
  const { hosts, where, preferences } = app;
  const chosen = useSyncExternalStore(preferences.subscribe, preferences.state);
  const { hostId, session: open } = useSyncExternalStore(where.subscribe, where.state);
  const deedsOf = useSessionDeeds(app);
  return groups.map((group) => (
    <SidebarGroup key={`${group.of} ${group.title}`} className="py-1">
      <SidebarGroupLabel>{groupTitle(group)}</SidebarGroupLabel>
      <SidebarGroupContent>
        <SidebarMenu>
          {group.rows.map((row) => {
            const host = hosts.find(row.hostId);
            return host && <SidebarRow key={keyOf(row)} row={row} host={host} showsProject={showsProject} deeds={deedsOf(row, filterBy && (() => filterBy(row)))} looking={row.hostId === hostId && row.session.id === open?.sessionId} chosen={chosen} now={listed.now} />;
          })}
        </SidebarMenu>
      </SidebarGroupContent>
    </SidebarGroup>
  ));
}
