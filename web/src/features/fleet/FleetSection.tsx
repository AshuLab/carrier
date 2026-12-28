import { cn } from 'cn';
import { ChevronRightIcon, EllipsisIcon, WorkflowIcon } from '@/components/icons';
import { useState, useSyncExternalStore } from 'react';
import { EmptyLine } from '@/components/EmptyState';
import { SidebarSection } from '@/components/SidebarSection';
import { Slots } from '@/components/Slots';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { DropdownMenu, DropdownMenuContent, DropdownMenuGroup, DropdownMenuLabel, DropdownMenuRadioGroup, DropdownMenuRadioItem, DropdownMenuTrigger } from '@/components/ui/dropdown-menu';
import { SidebarGroupLabel, SidebarMenu, SidebarMenuButton, SidebarMenuItem } from '@/components/ui/sidebar';
import type { Navigation } from '../../core/app/navigation.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { epicName } from '../../core/fleet/epics/actions.ts';
import { epicGroups } from '../../core/fleet/epics/groups.ts';
import { epicRows, isSameEpic, type EpicRow } from '../../core/fleet/epics/rows.ts';
import type { Fleet } from '../../core/fleet/fleet.ts';
import { fleetWork } from '../../core/fleet/standing.ts';
import type { PreferencesStore } from '../../core/preferences/preferences.ts';
import { timeWords } from '../../core/preferences/time.ts';
import { epicGroupTitle, epicLine, epicTitle, workTone, workWords } from './epic-words.ts';
import { EpicMark } from './EpicMark.tsx';
import { EpicPeek } from './EpicPeek.tsx';

const locale = navigator.language;
type Props = { fleet: Fleet; where: Navigation; preferences: PreferencesStore; isOpen: boolean; press(): void };

/** Fleet: what it is doing, the places it has and, open, its epics. */
export function FleetSection({ fleet, where, preferences, isOpen, press }: Props) {
  const link = useSyncExternalStore(fleet.subscribe, fleet.state);
  const { value: snapshot } = useSyncExternalStore(fleet.snapshot.subscribe, fleet.snapshot.state);
  const chosen = useSyncExternalStore(preferences.subscribe, preferences.state);
  const { view, epic: looked } = useSyncExternalStore(where.subscribe, where.state);
  const [query, setQuery] = useState<string>();
  const [turned, setTurned] = useState<Record<string, boolean>>({});
  const { 'sidebar.groupBy': by } = chosen;
  const { is, slots } = fleetWork(link, snapshot);
  const isRead = link.status === 'connected' && snapshot !== undefined;
  const rows = isRead ? epicRows(snapshot) : [];
  const groups = epicGroups(rows, by, query);
  const isSearching = Boolean(query?.trim());

  const line = (row: EpicRow) => {
    const isLooking = view === 'fleet' && looked !== undefined && isSameEpic(row, looked);
    return (
      <SidebarMenuItem key={epicName(row)}>
        <EpicPeek row={row} chosen={chosen} now={snapshot!.now} trigger={<SidebarMenuButton isActive={isLooking} aria-current={isLooking || undefined} className="h-auto items-start py-(--row-space) [&_svg]:size-3" onClick={() => where.openEpic({ repo: row.repo, issue: row.issue })} />}>
          <span className="flex h-5 items-center"><EpicMark row={row} /></span>
          <span className="flex min-w-0 flex-1 flex-col">
            <span className="flex items-start gap-2"><span className="line-clamp-2 leading-5">{epicTitle(row)}</span><span className="ml-auto shrink-0 text-xs leading-5 text-muted-foreground">{row.since !== undefined && timeWords(row.since, snapshot!.now, chosen, locale)}</span></span>
            <span className={cn('truncate text-xs text-muted-foreground', row.state === 'needsYou' && 'text-amber-600 dark:text-amber-500')}>#{row.issue} · {epicLine(row)}</span>
          </span>
        </EpicPeek>
      </SidebarMenuItem>
    );
  };

  return (
    <SidebarSection
      icon={<WorkflowIcon />} title={copy.fleetName(locale)} badge={<Badge variant={workTone(is)}>{workWords[is]}</Badge>}
      isCurrent={view === 'fleet' && looked === undefined} isOpen={isOpen} press={press}
      below={slots && (
        <span className="flex items-center gap-2 text-xs text-muted-foreground tabular-nums" role="img" aria-label={copy.sidebarSlotsBusy(locale, slots)}><Slots {...slots} isHeld={is !== 'running'} />{slots.busy}/{slots.total}</span>
      )}
      search={isRead && isOpen ? { query, setQuery, label: copy.sidebarSearchEpics(locale), closeLabel: copy.sidebarCloseEpicSearch(locale), disabled: rows.length === 0 } : undefined}
      tools={isRead && isOpen && (
        <DropdownMenu>
          <DropdownMenuTrigger render={<Button variant="ghost" size="icon-sm" aria-label={copy.sidebarGroupEpicsBy(locale)} title={copy.sidebarGroupEpicsBy(locale)} />}><EllipsisIcon /></DropdownMenuTrigger>
          <DropdownMenuContent align="end">
            <DropdownMenuGroup>
              <DropdownMenuLabel>{copy.sidebarGroupBy(locale)}</DropdownMenuLabel>
              <DropdownMenuRadioGroup value={by} onValueChange={(next) => preferences.set('sidebar.groupBy', next)}>
                <DropdownMenuRadioItem value="status">{copy.sidebarGroupByStatus(locale)}</DropdownMenuRadioItem>
                <DropdownMenuRadioItem value="repo">{copy.sidebarGroupByRepository(locale)}</DropdownMenuRadioItem>
              </DropdownMenuRadioGroup>
            </DropdownMenuGroup>
          </DropdownMenuContent>
        </DropdownMenu>
      )}
    >
      {isRead && rows.length === 0 && <EmptyLine>{copy.emptyNoEpicsLine(locale)}</EmptyLine>}
      {isSearching && groups.length === 0 && <EmptyLine>{copy.dictationNothingMatches(locale)}</EmptyLine>}
      {rows.length > 0 && groups.map((group) => {
        const key = `${by} ${group.title ?? group.of}`;
        const isFolded = isSearching === false && (turned[key] ?? group.startsFolded);
        return (
          <div key={key} className="px-2 pt-1">
            <SidebarGroupLabel className="w-full gap-1" render={<button type="button" aria-expanded={isFolded === false} disabled={isSearching} onClick={() => setTurned({ ...turned, [key]: isFolded === false })} />}>
              {epicGroupTitle(group)}<span className="ml-auto tabular-nums">{group.rows.length}</span>
              {isSearching || <ChevronRightIcon className={cn('size-3 transition-transform', isFolded || 'rotate-90')} />}
            </SidebarGroupLabel>
            {isFolded || <SidebarMenu>{group.rows.map(line)}</SidebarMenu>}
          </div>
        );
      })}
    </SidebarSection>
  );
}
