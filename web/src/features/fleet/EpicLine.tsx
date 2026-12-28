import { cn } from 'cn';
import { SparklesIcon } from '@/components/icons';
import { useSyncExternalStore } from 'react';
import { AccountMark } from '@/components/AccountMark';
import { Slots } from '@/components/Slots';
import { SidebarMenuButton } from '@/components/ui/sidebar';
import type { Host } from '../../core/app/hosts.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { EpicRow, Snapshot } from '../../core/fleet/epics/rows.ts';
import { ProjectIcon } from '../projects/ProjectIcon.tsx';
import { EpicMark } from './EpicMark.tsx';
import { EpicPeek } from './EpicPeek.tsx';
import { epicTitle } from './epic-words.ts';
import { besideWords, detailWords, progressOf, STAGES, toolsOf } from './sidebar-words.ts';
import type { Times } from './time-words.ts';

const locale = navigator.language;
type Props = { row: EpicRow; snapshot: Snapshot; times: Times; host: Host; isOff: boolean; byRepo: boolean; isLooking: boolean; open(): void };

/** An epic in the sidebar: what it is, how far along and who works on it. */
export function EpicLine({ row, snapshot, times, host, isOff, byRepo, isLooking, open }: Props) {
  const { projects } = useSyncExternalStore(host.catalog.subscribe, host.catalog.state);
  const project = projects.find(({ repo }) => repo?.toLowerCase() === row.repo.toLowerCase());
  const name = row.repo.split('/').at(-1)!;
  const steps = progressOf(row, isOff);
  const detail = detailWords(row, times, { isOff, byRepo });
  const isError = row.state === 'needsYou' && row.attention === 'error';
  return (
    <EpicPeek {...{ row, times, isOff }} trigger={<SidebarMenuButton isActive={isLooking} aria-current={isLooking || undefined} className={cn('h-auto items-start py-(--row-space)', isOff && 'opacity-60')} onClick={open} />}>
      <ProjectIcon host={host} project={project} path={project?.path ?? row.repo} name={project?.name ?? name} className="mt-0.5"><span className="absolute -right-1 -bottom-1 z-10 flex rounded-full bg-sidebar [&_svg]:size-3"><EpicMark row={row} isOff={isOff} /></span></ProjectIcon>
      <span className="flex min-w-0 flex-1 flex-col text-xs text-muted-foreground">
        <span className="flex items-baseline gap-2">
          <span className="truncate text-sm leading-5 text-sidebar-foreground">{epicTitle(row)}</span>
          <span className={cn('ml-auto shrink-0 tabular-nums', isError ? 'text-destructive' : row.state === 'needsYou' ? 'text-amber-600 dark:text-amber-500' : row.state === 'ready' && 'text-green-700 dark:text-green-500')}>{besideWords(row, times, isOff)}</span>
        </span>
        <span className="flex items-center gap-1">{row.single && <SparklesIcon aria-label={copy.sidebarSingleIssue(locale)} className="size-3! shrink-0" />}<span className="truncate">{name} · #{row.issue}</span></span>
        {(steps || detail) && (
          <span className="flex h-4 items-center gap-1.5">
            {steps && <span className="flex w-15 shrink-0"><Slots busy={steps.done} total={STAGES} next={steps.next === 'stopped' && isError ? 'failed' : steps.next} /></span>}
            <span className="truncate">{detail}</span>
            <span className="ml-auto flex shrink-0 gap-1">{toolsOf(row, snapshot).map((harness) => <AccountMark key={harness} account={{ name: harness, harness }} className="size-3!" />)}</span>
          </span>
        )}
      </span>
    </EpicPeek>
  );
}
