import { useSyncExternalStore } from 'react';
import { PlusIcon } from '@/components/icons';
import { SidebarGroup, SidebarGroupAction, SidebarGroupContent, SidebarGroupLabel, SidebarMenu } from '@/components/ui/sidebar';
import { beginInProject } from '../../core/app/from-session.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { AllSessionsState } from '../../core/app/all-sessions.ts';
import type { SessionGroup } from '../../core/sessions/groups.ts';
import { keyOf, type SessionRow } from '../../core/sessions/rows.ts';
import { groupTitle } from './session-words.ts';
import { SidebarRow } from './SidebarRow.tsx';
import { useSessionDeeds, type App } from './useSessionDeeds.ts';

const locale = navigator.language;
type Props = App & { listed: AllSessionsState; groups: SessionGroup[]; /** The groups are not the projects. */ showsProject?: boolean; filterBy?(row: SessionRow): void };

/** Sessions in the sidebar, under the name of each group. */
export function SidebarGroups({ listed, groups, showsProject = false, filterBy, ...app }: Props) {
  const { hosts, where, preferences } = app;
  const chosen = useSyncExternalStore(preferences.subscribe, preferences.state);
  const { hostId, session: open } = useSyncExternalStore(where.subscribe, where.state);
  const deedsOf = useSessionDeeds(app);
  return groups.map((group) => (
    <SidebarGroup key={`${group.of} ${group.title}`} className="group/group py-1">
      <SidebarGroupLabel>{groupTitle(group)}</SidebarGroupLabel>
      {(group.of === 'project' || group.of === 'scratch') && <SidebarGroupAction className="opacity-0 group-hover/group:opacity-100 focus-visible:opacity-100 pointer-coarse:opacity-100" aria-label={copy.sessionsNewIn(locale, { workspace: groupTitle(group) })} title={copy.sessionsNewIn(locale, { workspace: groupTitle(group) })} onClick={() => beginInProject(app, group.rows[0]!)}><PlusIcon /></SidebarGroupAction>}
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
