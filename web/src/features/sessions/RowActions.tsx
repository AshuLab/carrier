import { ArchiveIcon, ClockIcon, PinIcon, PinOffIcon, Trash2Icon, Undo2Icon } from '@/components/icons';
import type { ComponentProps, ReactElement } from 'react';
import { Button } from '@/components/ui/button';
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuSeparator, DropdownMenuTrigger } from '@/components/ui/dropdown-menu';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { SessionRow } from '../../core/sessions/rows.ts';
import { snoozeOffers } from '../../core/sessions/snooze.ts';
import { blockWords, offerTime, snoozeWords } from './session-words.ts';
import type { SessionDeeds } from './useSessionDeeds.ts';

const locale = navigator.language;
const Icon = ({ words, why, ...props }: ComponentProps<typeof Button> & { words: string; why?: string }): ReactElement => <Button variant="ghost" size="icon-xs" className="text-muted-foreground [&_svg]:size-3.5!" aria-label={words} title={why ?? words} disabled={why !== undefined} {...props} />;

/** What a row shows when it is pointed at: what was written in it thrown away, pin, put off and archive, or what brings it back. */
export function RowActions({ row, deeds, now, isFilled = false, hasDraft = false }: { row: SessionRow; deeds: SessionDeeds; now: number; /** It shows what was written in it. */ hasDraft?: boolean; /** Round and with a fill, over a row of a page. */ isFilled?: boolean }) {
  const { session, snoozed } = row;
  const look = isFilled ? ({ variant: 'secondary', size: 'icon', className: 'size-8.5 rounded-full bg-foreground/10 hover:bg-foreground/18 [&_svg]:size-4!' } as const) : undefined;
  if (session.archived) return <Icon {...look} words={copy.sessionRestore(locale)} onClick={deeds.restore}><Undo2Icon /></Icon>;
  return (
    <>
      {hasDraft && <Icon {...look} words={copy.sessionDraftDiscard(locale)} onClick={deeds.discardDraft}><Trash2Icon /></Icon>}
      <Icon {...look} words={session.pinned ? copy.sessionUnpin(locale) : copy.sessionPin(locale)} onClick={session.pinned ? deeds.unpin : deeds.pin}>{session.pinned ? <PinOffIcon /> : <PinIcon />}</Icon>
      {snoozed ? (
        <Icon {...look} words={copy.sessionUnsnooze(locale)} onClick={deeds.bringBack}><Undo2Icon /></Icon>
      ) : (
        <DropdownMenu>
          <DropdownMenuTrigger render={<Icon {...look} words={copy.sessionSnooze(locale)} why={blockWords(session, 'snooze')} />}><ClockIcon /></DropdownMenuTrigger>
          <DropdownMenuContent className="w-56" align="end">
            {snoozeOffers(now).map(({ option, until }) => <DropdownMenuItem key={option} onClick={() => deeds.snooze(until)}>{snoozeWords[option]}<span className="ml-auto text-xs text-muted-foreground tabular-nums">{offerTime(until, now, deeds.chosen())}</span></DropdownMenuItem>)}
            <DropdownMenuSeparator />
            <DropdownMenuItem onClick={deeds.snoozeUntil}>{copy.snoozeCustom(locale)}</DropdownMenuItem>
          </DropdownMenuContent>
        </DropdownMenu>
      )}
      <Icon {...look} words={copy.sessionArchive(locale)} why={blockWords(session, 'archive')} onClick={deeds.archive}><ArchiveIcon /></Icon>
    </>
  );
}
