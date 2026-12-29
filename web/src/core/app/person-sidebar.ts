import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { noFilter } from '../sessions/filter.ts';
import { sortInUse, type SessionSort } from '../sessions/groups.ts';
import { sidebar } from '../sessions/lists.ts';
import type { SessionRow } from '../sessions/rows.ts';
import type { AllSessionsState } from './all-sessions.ts';
import { chosenHosts } from './host-choices.ts';

/** The order the person chose for their sessions. */
export const chosenSort = (preferences: PreferencesStore, hosts: number): SessionSort => sortInUse(preferences.isChosen('sidebar.sessionSort') ? preferences.state()['sidebar.sessionSort'] : undefined, hosts);

/** The sidebar as the person left it: its order, and the hosts they folded, hid or muted. */
export function personSidebar({ rows, hosts, now }: AllSessionsState, preferences: PreferencesStore, query = '', filter = noFilter) {
  const chosen = preferences.state();
  const treated = {
    hosts,
    folded: chosenHosts(chosen['sidebar.foldedHosts']),
    hidden: chosenHosts(chosen['sidebar.hiddenHosts']),
    muted: chosenHosts(chosen['notify.mutedHosts']),
  };
  return sidebar(rows, treated, chosenSort(preferences, hosts.length), { query, filter, now });
}
/** Its sessions from top to bottom. */
export const sidebarOrder = ({ pinned, sections, groups }: ReturnType<typeof sidebar>): SessionRow[] => [...pinned, ...sections.flatMap((section) => section.groups), ...groups].flatMap(({ rows }) => rows);
