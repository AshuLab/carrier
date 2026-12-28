import { cn } from 'cn';
import { ChevronRightIcon, EllipsisIcon, PauseIcon, PlayIcon, SendIcon } from '@/components/icons';
import { useState, useSyncExternalStore } from 'react';
import { EmptyLine } from '@/components/EmptyState';
import { SidebarSection } from '@/components/SidebarSection';
import { Slots } from '@/components/Slots';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { DropdownMenu, DropdownMenuContent, DropdownMenuGroup, DropdownMenuLabel, DropdownMenuRadioGroup, DropdownMenuRadioItem, DropdownMenuTrigger } from '@/components/ui/dropdown-menu';
import { SidebarGroupLabel, SidebarMenu, SidebarMenuItem } from '@/components/ui/sidebar';
import type { Navigation } from '../../core/app/navigation.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { Host } from '../../core/app/hosts.ts';
import { epicName, type EpicActions } from '../../core/fleet/epics/actions.ts';
import { epicGroups } from '../../core/fleet/epics/groups.ts';
import { epicRows, isSameEpic } from '../../core/fleet/epics/rows.ts';
import type { Fleet } from '../../core/fleet/fleet.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import type { FleetButton } from './control-words.ts';
import { workTone, workWords } from './epic-words.ts';
import { EpicLine } from './EpicLine.tsx';
import { groupCount, groupTitle } from './sidebar-words.ts';
import type { Times } from './time-words.ts';
import { useFleetControl } from './useFleetControl.ts';

const locale = navigator.language;
const quick: Partial<Record<FleetButton, string>> = { pause: copy.sidebarPauseFleet(locale), resume: copy.sidebarResumeFleet(locale), start: copy.sidebarStartFleet(locale), retry: copy.sidebarStartFleet(locale) };
type Props = { fleet: Fleet; epics: EpicActions; host: Host; where: Navigation; preferences: PreferencesStore; isOpen: boolean; press(): void };

/** Fleet: what it is doing, the places it has and, open, its epics. */
export function FleetSection({ fleet, epics, host, where, preferences, isOpen, press }: Props) {
  const { shown, work: { is, slots: known }, config, control, isDisabled, press: pressFleet } = useFleetControl({ fleet, epics, host, where, preferences });
  const chosen = useSyncExternalStore(preferences.subscribe, preferences.state);
  const { view, epic: looked } = useSyncExternalStore(where.subscribe, where.state);
  const [query, setQuery] = useState<string>();
  const [turned, setTurned] = useState<Record<string, boolean>>({});
  const { 'sidebar.groupBy': by } = chosen;
  const isRead = shown !== undefined;
  const isOff = shown?.isOff === true;
  const rows = isRead ? epicRows(shown.snapshot) : [];
  const groups = epicGroups(rows, by, query);
  const isSearching = Boolean(query?.trim());
  const places = config.value?.config.limits.maxConcurrentEpics;
  const slots = known ?? (is === 'stopped' && places !== undefined ? { busy: 0, total: places } : undefined);
  const isHome = view === 'fleet' && looked === undefined;
  const times: Times | undefined = shown && { now: shown.snapshot.now, chosen, isHeld: shown.snapshot.paused || shown.snapshot.stopping === true };
  const isOnItsWay = control.is === 'starting' || control.is === 'failed';
  const button = isHome ? undefined : control.buttons.find((one) => quick[one] !== undefined && isDisabled(one) === false); // its page has the same one, larger

  return (
    <SidebarSection
      icon={<SendIcon />} title={copy.fleetName(locale)} end={<>
        <Badge variant={control.is === 'failed' ? 'destructive' : isOnItsWay ? 'secondary' : workTone(is)} className="h-4.5 text-[0.6875rem]">{isOnItsWay ? control.title : workWords[is]}</Badge>
        {button && <Button variant="secondary" size="icon-xs" className="relative z-10 -mr-1 [&_svg]:fill-current" aria-label={quick[button]} title={quick[button]} onClick={() => pressFleet(button)}>{button === 'pause' ? <PauseIcon /> : <PlayIcon />}</Button>}
      </>}
      isCurrent={isHome} isOpen={isOpen} press={press}
      below={slots && (
        <span className="flex items-center gap-2 text-xs text-muted-foreground tabular-nums" role="img" aria-label={copy.sidebarSlotsBusy(locale, slots)}><Slots {...slots} isHeld={is !== 'running'} />{slots.busy}/{slots.total}</span>
      )}
      search={isRead && isOpen ? { query, setQuery, label: copy.sidebarSearchEpics(locale), closeLabel: copy.sidebarCloseEpicSearch(locale), disabled: rows.length === 0 } : undefined}
      tools={isRead && isOpen && <DropdownMenu>
          <DropdownMenuTrigger render={<Button variant="ghost" size="icon-xs" aria-label={copy.sidebarGroupEpicsBy(locale)} title={copy.sidebarGroupEpicsBy(locale)} />}><EllipsisIcon /></DropdownMenuTrigger>
          <DropdownMenuContent align="end">
            <DropdownMenuGroup>
              <DropdownMenuLabel>{copy.sidebarGroupBy(locale)}</DropdownMenuLabel>
              <DropdownMenuRadioGroup value={by} onValueChange={(next) => preferences.set('sidebar.groupBy', next)}>
                <DropdownMenuRadioItem value="status">{copy.sidebarGroupByStatus(locale)}</DropdownMenuRadioItem>
                <DropdownMenuRadioItem value="repo">{copy.sidebarGroupByRepository(locale)}</DropdownMenuRadioItem>
              </DropdownMenuRadioGroup>
            </DropdownMenuGroup>
          </DropdownMenuContent>
        </DropdownMenu>}
    >
      {isRead && rows.length === 0 && <EmptyLine>{copy.emptyNoEpicsLine(locale)}</EmptyLine>}
      {isSearching && groups.length === 0 && <EmptyLine>{copy.dictationNothingMatches(locale)}</EmptyLine>}
      {rows.length > 0 && groups.map((group) => {
        const key = `${by} ${group.title ?? group.of}`;
        const isFolded = isSearching === false && (turned[key] ?? group.startsFolded);
        return (
          <div key={key} className="px-2 pt-1">
            <SidebarGroupLabel className="w-full gap-1" render={<button type="button" aria-expanded={isFolded === false} disabled={isSearching} onClick={() => setTurned({ ...turned, [key]: isFolded === false })} />}>
              {groupTitle(group, shown!.snapshot, isOff)}<span className="ml-auto tabular-nums">{groupCount(group, shown!.snapshot, { isOff, isSearching })}</span>
              {isSearching || <ChevronRightIcon className={cn('size-3 transition-transform', isFolded || 'rotate-90')} />}
            </SidebarGroupLabel>
            {isFolded || <SidebarMenu>{group.rows.map((row) => <SidebarMenuItem key={epicName(row)}><EpicLine {...{ row, host, isOff }} snapshot={shown!.snapshot} times={times!} byRepo={by === 'repo'} isLooking={view === 'fleet' && looked !== undefined && isSameEpic(row, looked)} open={() => where.openEpic({ repo: row.repo, issue: row.issue })} /></SidebarMenuItem>)}</SidebarMenu>}
          </div>
        );
      })}
    </SidebarSection>
  );
}
