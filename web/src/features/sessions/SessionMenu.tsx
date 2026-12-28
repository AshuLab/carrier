import type { ComponentProps, ReactElement, ReactNode } from 'react';
import { ContextMenu, ContextMenuContent, ContextMenuItem, ContextMenuSeparator, ContextMenuSub, ContextMenuSubContent, ContextMenuSubTrigger, ContextMenuTrigger } from '@/components/ui/context-menu';
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuSeparator, DropdownMenuSub, DropdownMenuSubContent, DropdownMenuSubTrigger, DropdownMenuTrigger } from '@/components/ui/dropdown-menu';
import * as copy from '../../core/copy/copy.generated.ts';
import { sessionMenu, type SessionMenuItem } from '../../core/sessions/menu.ts';
import type { SessionRow } from '../../core/sessions/rows.ts';
import type { SessionDeeds } from './useSessionDeeds.ts';
import { blockWords, offerTime, snoozeWords } from './session-words.ts';

const locale = navigator.language;
type Line = { words: string; end?: string; run?(): void; why?: string; off?: boolean; destructive?: boolean; more?: Line[] };

const plain = {
  stop: copy.sessionMenuStop, pin: copy.sessionPin, unpin: copy.sessionUnpin, bringBack: copy.sessionUnsnooze, markRead: copy.sessionMenuMarkRead, markUnread: copy.sessionMenuMarkUnread,
  sleep: copy.sessionMenuSleep, rename: copy.sessionMenuRename, newTitle: copy.sessionMenuRegenerateTitle, archive: copy.sessionArchive, restore: copy.sessionRestore, delete: copy.sessionMenuDelete,
};
const copied = { path: copy.sessionMenuPath, branch: copy.sessionMenuBranchName, id: copy.sessionMenuSessionId };

function lineOf(item: SessionMenuItem, row: SessionRow, deeds: SessionDeeds, now: number): Line {
  const off = item.off !== undefined;
  if (item.do === 'snooze') return { words: copy.sessionSnooze(locale), off, why: blockWords(row.session, 'snooze'), more: [...item.offers.map(({ option, until }) => ({ words: snoozeWords[option], end: offerTime(until, now, deeds.chosen()), run: () => deeds.snooze(until) })), { words: copy.snoozeCustom(locale), run: deeds.snoozeUntil }] };
  if (item.do === 'copy') return { words: copy.sessionMenuCopy(locale), more: item.of.map(({ what, words }) => ({ words: copied[what](locale), run: () => void navigator.clipboard.writeText(words) })) };
  if (item.do === 'newSession') return { words: item.branch === undefined ? copy.sessionMenuNewInProject(locale) : copy.sessionMenuNewOnBranch(locale, { branch: item.branch }), run: deeds.newSession };
  if (item.do === 'projectSettings') return { words: copy.sessionMenuProjectSettings(locale), run: deeds.projectSettings };
  if (item.do === 'filterBy') return { words: copy.sessionMenuFilterBy(locale, { workspace: row.project || copy.sessionScratch(locale) }), run: deeds.filterBy };
  const why = item.off === 'looking' ? copy.sessionMenuMarkWhy(locale) : off ? blockWords(row.session, 'archive') : undefined;
  return { words: plain[item.do](locale), off, why, destructive: item.do === 'delete', run: deeds[item.do] };
}

const parts = {
  context: { Item: ContextMenuItem, Line: ContextMenuSeparator, Sub: ContextMenuSub, SubTrigger: ContextMenuSubTrigger, SubContent: ContextMenuSubContent },
  button: { Item: DropdownMenuItem, Line: DropdownMenuSeparator, Sub: DropdownMenuSub, SubTrigger: DropdownMenuSubTrigger, SubContent: DropdownMenuSubContent },
};

function Lines({ lines, as }: { lines: Line[]; as: keyof typeof parts }) {
  const { Item, Sub, SubTrigger, SubContent } = parts[as];
  return lines.map(({ words, end, run, why, off, destructive, more }) =>
    more === undefined ? (
      <Item key={words} disabled={off} title={why} variant={destructive ? 'destructive' : 'default'} onClick={run}>{words}{end && <span className="ml-auto text-xs text-muted-foreground tabular-nums">{end}</span>}</Item>
    ) : (
      <Sub key={words}>
        <SubTrigger disabled={off} title={why}>{words}</SubTrigger>
        <SubContent><Lines lines={more} as={as} /></SubContent>
      </Sub>
    ));
}

type Props = { row: SessionRow; deeds: SessionDeeds; looking: boolean; inList: boolean; now: number };
/** What can be done with a session now, in the parts of `sessionMenu`. */
function Menu({ row, deeds, looking, inList, now, as }: Props & { as: keyof typeof parts }) {
  const { Line: Separator } = parts[as];
  const { projects, home } = deeds.place();
  return sessionMenu(row, { looking, inList, canFilter: deeds.filterBy !== undefined, projects, home }, now).map((part, at) => (
    <div key={part[0]!.do} role="none">
      {at > 0 && <Separator />}
      <Lines lines={part.map((item) => lineOf(item, row, deeds, now))} as={as} />
    </div>
  ));
}

/** The menu of a right click on what is in it. */
export function SessionContextMenu({ children, trigger, ...menu }: Props & { trigger: ReactElement; children: ReactNode }) {
  return (
    <ContextMenu>
      <ContextMenuTrigger render={trigger}>{children}</ContextMenuTrigger>
      <ContextMenuContent className="w-60"><Menu {...menu} as="context" /></ContextMenuContent>
    </ContextMenu>
  );
}

/** The same behind a button. */
export function SessionMenuButton({ children, trigger, ...menu }: Props & Pick<ComponentProps<typeof SessionContextMenu>, 'trigger' | 'children'>) {
  return (
    <DropdownMenu>
      <DropdownMenuTrigger render={trigger}>{children}</DropdownMenuTrigger>
      <DropdownMenuContent className="w-60" align="end"><Menu {...menu} as="button" /></DropdownMenuContent>
    </DropdownMenu>
  );
}
