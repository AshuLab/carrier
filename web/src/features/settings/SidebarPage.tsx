import { useMemo, useSyncExternalStore } from 'react';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { Row, RowGroup } from '@/components/Rows';
import { SidebarMenuButton } from '@/components/ui/sidebar';
import { LOCAL, shownHosts } from '../../core/app/hosts.ts';
import { chosenSort } from '../../core/app/person-sidebar.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { sampleRows } from '../../core/sessions/samples.ts';
import { RowFace } from '../sessions/RowFace.tsx';
import { sortWords, titleOf } from '../sessions/session-words.ts';
import { rowLook } from '../sessions/SidebarRow.tsx';
import { Preview } from './Preview.tsx';
import { choicesOf, SegmentedRow, SelectRow, SwitchRow, usePreferences } from './preference-rows.tsx';
import type { SettingsProps } from './settings-props.ts';

const locale = navigator.language;

export function SidebarPage({ hosts, preferences }: SettingsProps) {
  const { length: count } = shownHosts(useSyncExternalStore(hosts.subscribe, hosts.state).hosts);
  usePreferences(preferences);
  return (
    <>
      <RowGroup title={copy.sidebarSettingsOrder(locale)}>
        <SelectRow preferences={preferences} name="sidebar.groupBy" title={copy.sidebarGroupEpicsBy(locale)} detail={copy.sidebarSettingsGroupEpicsByDetail(locale)} choices={choicesOf({ status: copy.sidebarGroupByStatus(locale), repo: copy.sidebarGroupByRepository(locale) })} />
        <Row title={copy.sessionsSortBy(locale)} detail={copy.sidebarSettingsSortSessionsDetail(locale)}><ChoiceSelect label={copy.sessionsSortBy(locale)} value={chosenSort(preferences, count)} choices={choicesOf(sortWords).filter(({ value }) => value !== 'host' || count > 1)} choose={(sort) => preferences.set('sidebar.sessionSort', sort)} /></Row>
        <SegmentedRow preferences={preferences} name="sidebar.hostStyle" title={copy.sidebarSettingsHostStyle(locale)} detail={copy.sidebarSettingsHostStyleDetail(locale)} choices={choicesOf({ header: copy.hostStyle(locale, { style: 'header' }), box: copy.hostStyle(locale, { style: 'other' }) })} />
        <SelectRow preferences={preferences} name="sidebar.archiveSort" title={copy.sidebarSettingsSortArchive(locale)} detail={copy.sidebarSettingsSortArchiveDetail(locale)} choices={choicesOf({ dateArchived: copy.archiveSortDateArchived(locale), project: copy.archiveSortProject(locale) })} />
      </RowGroup>
      <RowGroup title={copy.sidebarSettingsSessionRows(locale)}>
        <SwitchRow preferences={preferences} name="sidebar.row.icon" title={copy.sidebarSettingsProjectIcon(locale)} detail={copy.sidebarSettingsProjectIconDetail(locale)} />
        <SwitchRow preferences={preferences} name="sidebar.row.branch" title={copy.sidebarSettingsBranch(locale)} detail={copy.sidebarSettingsBranchDetail(locale)} />
        <SwitchRow preferences={preferences} name="sidebar.row.pullRequest" title={copy.sidebarSettingsPullRequest(locale)} detail={copy.sidebarSettingsPullRequestDetail(locale)} />
        <SwitchRow preferences={preferences} name="sidebar.row.diff" title={copy.sidebarSettingsLinesChanged(locale)} detail={copy.sidebarSettingsLinesChangedDetail(locale)} />
        <SwitchRow preferences={preferences} name="sidebar.row.providers" title={copy.sidebarSettingsProviders(locale)} detail={copy.sidebarSettingsProvidersDetail(locale)} />
        <SwitchRow preferences={preferences} name="sidebar.row.age" title={copy.sidebarSettingsAge(locale)} detail={copy.sidebarSettingsAgeDetail(locale)} />
        <Samples hosts={hosts} preferences={preferences} />
      </RowGroup>
    </>
  );
}

/** Three rows drawn as the sidebar would. */
function Samples({ hosts, preferences }: Pick<SettingsProps, 'hosts' | 'preferences'>) {
  const chosen = usePreferences(preferences);
  const [rows, now] = useMemo(() => {
    const at = Date.now();
    return [sampleRows(LOCAL, [copy.sidebarSettingsSampleIdle(locale), copy.sidebarSettingsSampleDone(locale), copy.sidebarSettingsSampleWaiting(locale)], at), at] as const;
  }, []);
  return (
    <Preview>
      <div inert className="w-full max-w-sm rounded-lg bg-sidebar p-2 text-sidebar-foreground">
        {rows.map((row) => <SidebarMenuButton key={row.session.id} className={rowLook} render={<div />}><RowFace row={row} host={hosts.find(LOCAL)!} chosen={chosen} now={now} showsProject hasDraft={false} title={<span className="truncate">{titleOf(row.session)}</span>} /></SidebarMenuButton>)}
      </div>
    </Preview>
  );
}
