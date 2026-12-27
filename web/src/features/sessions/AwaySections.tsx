import { AlarmClockIcon, ArchiveIcon, EllipsisIcon } from '@/components/icons';
import { useState, useSyncExternalStore } from 'react';
import { EmptyLine } from '@/components/EmptyState';
import { SidebarSection } from '@/components/SidebarSection';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { DropdownMenu, DropdownMenuContent, DropdownMenuRadioGroup, DropdownMenuRadioItem, DropdownMenuTrigger } from '@/components/ui/dropdown-menu';
import type { AllSessions } from '../../core/app/all-sessions.ts';
import type { SidebarSectionName } from '../../core/app/sidebar-section.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { archiveList, counts, snoozedPage } from '../../core/sessions/lists.ts';
import { sortWords } from './session-words.ts';
import { SidebarGroups } from './SidebarGroups.tsx';
import type { App } from './useSessionDeeds.ts';

const locale = navigator.language;
type Props = App & { all: AllSessions; open: SidebarSectionName; setOpen(section: SidebarSectionName): void };
const list = 'flex-none [&>div:last-child]:max-h-56';

/** Under the sessions, the ones put off and the archived, each only while it has one. */
export function AwaySections({ all, open, setOpen, ...app }: Props) {
  const { where, preferences } = app;
  const listed = useSyncExternalStore(all.subscribe, all.state);
  const { 'sidebar.archiveListSort': sort } = useSyncExternalStore(preferences.subscribe, preferences.state);
  const { view } = useSyncExternalStore(where.subscribe, where.state);
  const [query, setQuery] = useState<string>();
  const { rows, hosts, now } = listed;
  const { snoozed, archived } = counts(rows);
  const [isSnoozed, isArchive] = [open === 'snoozed', open === 'archive'];
  const back = isSnoozed ? snoozedPage(rows, hosts, { query, now }) : [];
  if (snoozed + archived === 0) return null;
  return (
    <div className="shrink-0 border-t pt-1">
      {snoozed > 0 && (
        <SidebarSection
          className={list} icon={<AlarmClockIcon />} title={copy.snoozedTitle(locale)} badge={<Badge variant="secondary">{snoozed}</Badge>}
          isOpen={isSnoozed} press={() => setOpen(isSnoozed ? 'sessions' : 'snoozed')}
          search={{ query, setQuery, label: copy.snoozedSearch(locale), closeLabel: copy.archiveClearSearch(locale) }}
        >
          <SidebarGroups {...app} listed={listed} groups={back} showsProject />
          {back.length === 0 && <EmptyLine>{copy.emptyNoSessionsMatchTitle(locale)}</EmptyLine>}
        </SidebarSection>
      )}
      {archived > 0 && (
        <SidebarSection
          className={list} icon={<ArchiveIcon />} title={copy.archiveTitle(locale)} badge={<Badge variant="secondary">{archived}</Badge>}
          isCurrent={view === 'archive'} isOpen={isArchive} press={() => setOpen(isArchive ? 'sessions' : 'archive')}
          search={{ setQuery: () => where.show('archive'), label: copy.archiveSearch(locale), closeLabel: '' }}
          tools={(
            <DropdownMenu>
              <DropdownMenuTrigger render={<Button variant="ghost" size="icon-sm" aria-label={copy.archiveSort(locale)} title={copy.archiveSort(locale)} />}><EllipsisIcon /></DropdownMenuTrigger>
              <DropdownMenuContent align="end" className="w-44">
                <DropdownMenuRadioGroup value={sort} onValueChange={(next) => preferences.set('sidebar.archiveListSort', next as typeof sort)}>
                  {(['workspace', 'age'] as const).map((one) => <DropdownMenuRadioItem key={one} value={one}>{sortWords[one]}</DropdownMenuRadioItem>)}
                </DropdownMenuRadioGroup>
              </DropdownMenuContent>
            </DropdownMenu>
          )}
        >
          <SidebarGroups {...app} listed={listed} groups={isArchive ? archiveList(rows, hosts, sort, now) : []} showsProject={sort !== 'workspace'} />
        </SidebarSection>
      )}
    </div>
  );
}
