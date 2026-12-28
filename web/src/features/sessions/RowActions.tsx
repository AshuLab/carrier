import { AlarmClockIcon, AlarmClockOffIcon, ArchiveIcon, PinIcon, PinOffIcon } from '@/components/icons';
import type { ComponentProps, ReactElement } from 'react';
import { Button } from '@/components/ui/button';
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuSeparator, DropdownMenuTrigger } from '@/components/ui/dropdown-menu';
import * as copy from '../../core/copy/copy.generated.ts';
import type { SessionRow } from '../../core/sessions/rows.ts';
import { snoozeOffers } from '../../core/sessions/snooze.ts';
import { blockWords, offerTime, snoozeWords } from './session-words.ts';
import type { SessionDeeds } from './useSessionDeeds.ts';

const locale = navigator.language;
const Icon = ({ words, why, ...props }: ComponentProps<typeof Button> & { words: string; why?: string }): ReactElement => <Button variant="ghost" size="icon-xs" aria-label={words} title={why ?? words} disabled={why !== undefined} {...props} />;

/** What a row shows when it is pointed at: pin, put off and archive. */
export function RowActions({ row, deeds, now }: { row: SessionRow; deeds: SessionDeeds; now: number }) {
  const { session, snoozed } = row;
  return (
    <>
      <Icon words={session.pinned ? copy.sessionUnpin(locale) : copy.sessionPin(locale)} onClick={session.pinned ? deeds.unpin : deeds.pin}>{session.pinned ? <PinOffIcon /> : <PinIcon />}</Icon>
      {snoozed ? (
        <Icon words={copy.sessionUnsnooze(locale)} onClick={deeds.bringBack}><AlarmClockOffIcon /></Icon>
      ) : (
        <DropdownMenu>
          <DropdownMenuTrigger render={<Icon words={copy.sessionSnooze(locale)} why={blockWords(session, 'snooze')} />}><AlarmClockIcon /></DropdownMenuTrigger>
          <DropdownMenuContent className="w-56" align="end">
            {snoozeOffers(now).map(({ option, until }) => <DropdownMenuItem key={option} onClick={() => deeds.snooze(until)}>{snoozeWords[option]}<span className="ml-auto text-xs text-muted-foreground tabular-nums">{offerTime(until, now, deeds.chosen())}</span></DropdownMenuItem>)}
            <DropdownMenuSeparator />
            <DropdownMenuItem onClick={deeds.snoozeUntil}>{copy.snoozeCustom(locale)}</DropdownMenuItem>
          </DropdownMenuContent>
        </DropdownMenu>
      )}
      <Icon words={copy.sessionArchive(locale)} why={blockWords(session, 'archive')} onClick={deeds.archive}><ArchiveIcon /></Icon>
    </>
  );
}
