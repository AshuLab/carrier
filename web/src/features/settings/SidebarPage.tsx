import { RowGroup } from '@/components/Rows';
import * as copy from '../../core/copy/copy.generated.ts';
import { sortWords } from '../sessions/session-words.ts';
import { choicesOf, SelectRow, SwitchRow } from './preference-rows.tsx';
import type { SettingsProps } from './settings-props.ts';

const locale = navigator.language;

export function SidebarPage({ preferences }: SettingsProps) {
  return (
    <>
      <RowGroup title={copy.sidebarSettingsOrder(locale)}>
        <SelectRow preferences={preferences} name="sidebar.sessionSort" title={copy.sessionsSortBy(locale)} detail={copy.sidebarSettingsSortSessionsDetail(locale)} choices={choicesOf(sortWords)} />
        <SelectRow preferences={preferences} name="sidebar.archiveSort" title={copy.sidebarSettingsSortArchive(locale)} detail={copy.sidebarSettingsSortArchiveDetail(locale)} choices={choicesOf({ dateArchived: copy.archiveSortDateArchived(locale), project: copy.archiveSortProject(locale) })} />
        <SelectRow preferences={preferences} name="sidebar.groupBy" title={copy.sidebarGroupEpicsBy(locale)} detail={copy.sidebarSettingsGroupEpicsByDetail(locale)} choices={choicesOf({ status: copy.sidebarGroupByStatus(locale), repo: copy.sidebarGroupByRepository(locale) })} />
      </RowGroup>
      <RowGroup title={copy.sidebarSettingsSessionRows(locale)}>
        <SwitchRow preferences={preferences} name="sidebar.row.branch" title={copy.sidebarSettingsBranch(locale)} detail={copy.sidebarSettingsBranchDetail(locale)} />
        <SwitchRow preferences={preferences} name="sidebar.row.age" title={copy.sidebarSettingsAge(locale)} detail={copy.sidebarSettingsAgeDetail(locale)} />
      </RowGroup>
    </>
  );
}
