import { cn } from 'cn';
import { Dot } from '@/components/Dot';
import { BellOffIcon, ChevronRightIcon, EllipsisIcon, ServerIcon } from '@/components/icons';
import { iconMark } from '@/components/mark-choices';
import { markOf } from '@/components/marks';
import { RowButton } from '@/components/RowButton';
import { colorNames, isColor, tintOf, type ColorName } from '@/components/tones';
import { Button } from '@/components/ui/button';
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuRadioGroup, DropdownMenuRadioItem, DropdownMenuSeparator, DropdownMenuSub, DropdownMenuSubContent, DropdownMenuSubTrigger, DropdownMenuTrigger } from '@/components/ui/dropdown-menu';
import { chosenHosts, setHostChoice, setHostColor } from '../../core/app/host-choices.ts';
import { LOCAL } from '../../core/app/hosts.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { HostSection } from '../../core/sessions/lists.ts';
import { hostIcons } from '../settings/machine/host-icons.ts';
import type { App } from './useSessionDeeds.ts';

const locale = navigator.language;
const NONE = '';
const colorWords = (which: ColorName) => (which === 'lime' ? copy.hostColorLime(locale) : which === 'fuchsia' ? copy.hostColorFuchsia(locale) : copy.providersColorName(locale, { which }));

/** The name of a host over its sessions: it folds them, and its menu has what is done to the host. */
export function HostHeader({ section: { host: { id, name }, folded, attention }, color, hosts, where, preferences }: App & { section: HostSection; color?: string }) {
  const all = hosts.state().hosts;
  const { record, connection } = hosts.find(id)!;
  const isMuted = chosenHosts(preferences.state()['notify.mutedHosts']).includes(id);
  const isHere = id === LOCAL;
  const Mark = markOf(record?.icon) ?? ServerIcon;
  return (
    <div className={cn('group/host relative flex h-8 items-center gap-2 rounded-md pr-1 pl-2 text-sm hover:bg-sidebar-accent', isColor(color) && 'bg-(--tint)/22 hover:bg-(--tint)/30 dark:bg-(--tint-dark)/22 dark:hover:bg-(--tint-dark)/30')}>
      <ChevronRightIcon aria-hidden className={cn('size-3.5 shrink-0 text-muted-foreground', folded || 'rotate-90')} />
      <Mark aria-hidden className={cn('size-4 shrink-0 text-muted-foreground', isColor(color) && 'text-(--tint-text) dark:text-(--tint-text-dark)')} />
      <RowButton className="block truncate font-semibold" aria-expanded={folded === false} aria-label={folded ? copy.hostUnfold(locale, { name }) : copy.hostFold(locale, { name })} onClick={() => setHostChoice(preferences, 'sidebar.foldedHosts', all, id, folded === false)}>{name}</RowButton>
      {isMuted && <span role="img" aria-label={copy.hostMuted(locale)} title={copy.hostMutedHelp(locale)} className="relative"><BellOffIcon className="size-3 shrink-0 text-muted-foreground" /></span>}
      {attention && <Dot tone="attention" label={copy.sessionStatusNeedsYou(locale)} />}
      <DropdownMenu>
        <DropdownMenuTrigger render={<Button variant="ghost" size="icon-xs" className="relative ml-auto opacity-0 group-focus-within/host:opacity-100 group-hover/host:opacity-100 data-popup-open:opacity-100 pointer-coarse:opacity-100" aria-label={`${copy.hostMore(locale)}: ${name}`} title={copy.hostMore(locale)} />}><EllipsisIcon /></DropdownMenuTrigger>
        <DropdownMenuContent align="end" className="w-56">
          <DropdownMenuItem onClick={connection.again}>{copy.hostReconnect(locale)}</DropdownMenuItem>
          <DropdownMenuSub>
            <DropdownMenuSubTrigger>{copy.projectsColor(locale)}</DropdownMenuSubTrigger>
            <DropdownMenuSubContent>
              <DropdownMenuRadioGroup value={isColor(color) ? color : NONE} onValueChange={(next: string) => setHostColor(preferences, all, id, next || undefined)}>
                <DropdownMenuRadioItem value={NONE}>{copy.hostColorAuto(locale)}</DropdownMenuRadioItem>
                {colorNames.map((one) => <DropdownMenuRadioItem key={one} value={one}><span aria-hidden className="size-3 rounded-full bg-(--tint) dark:bg-(--tint-dark)" style={tintOf(one)} />{colorWords(one)}</DropdownMenuRadioItem>)}
              </DropdownMenuRadioGroup>
            </DropdownMenuSubContent>
          </DropdownMenuSub>
          <DropdownMenuSub>
            <DropdownMenuSubTrigger disabled={isHere} title={isHere ? copy.hostIconThisMacNote(locale) : undefined}>{copy.serversIconTitle(locale)}</DropdownMenuSubTrigger>
            <DropdownMenuSubContent>
              <DropdownMenuRadioGroup value={record?.icon ?? 'server'} onValueChange={(next: string) => void hosts.edit(id, { icon: hostIcons.find(([icon]) => icon === next)![0] })}>
                {hostIcons.map(([icon, words]) => <DropdownMenuRadioItem key={icon} value={icon}>{iconMark(icon)}{words}</DropdownMenuRadioItem>)}
              </DropdownMenuRadioGroup>
            </DropdownMenuSubContent>
          </DropdownMenuSub>
          <DropdownMenuItem onClick={() => where.settings.show(isHere ? 'server' : `hosts/${encodeURIComponent(id)}`)}>{copy.hostSettings(locale)}</DropdownMenuItem>
          {isHere || (
            <>
              <DropdownMenuSeparator />
              <DropdownMenuItem onClick={() => setHostChoice(preferences, 'notify.mutedHosts', all, id, isMuted === false)}>{isMuted ? copy.hostUnmute(locale) : copy.hostMute(locale)}</DropdownMenuItem>
              <DropdownMenuItem onClick={() => setHostChoice(preferences, 'sidebar.hiddenHosts', all, id, true)}>{copy.hostHide(locale)}</DropdownMenuItem>
            </>
          )}
        </DropdownMenuContent>
      </DropdownMenu>
    </div>
  );
}
