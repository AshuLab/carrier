import { cn } from 'cn';
import { UserIcon } from '@/components/icons';
import { AccountMark } from '@/components/AccountMark';
import { ProjectTile } from '@/components/ProjectTile';
import { Avatar, AvatarFallback } from '@/components/ui/avatar';
import type { Identity } from '../../../core/settings/identities.ts';

type Props = { /** Absent when there is none, or it is not there. */ identity?: Identity; /** What the role runs on, at the corner. */ account?: { name: string; harness: string; icon?: string; color?: string }; /** At the top of a screen. */ isLarge?: boolean };

const initials = (bot: string) => bot.split(/[^\p{L}\p{N}]+/u).filter(Boolean).slice(0, 2).join(' ');

/** Who a role signs as: the letters of its bot on its color, or a person for the one of this machine. */
export const SignerAvatar = ({ identity, account, isLarge }: Props) => (
  <span className="relative">
    {identity?.kind === 'forge' ? <ProjectTile path={identity.agent} name={initials(identity.agent)} className={isLarge ? 'size-16 rounded-2xl after:rounded-2xl **:data-[slot=avatar-fallback]:rounded-2xl **:data-[slot=avatar-fallback]:text-xl' : 'size-9'} />
      : <Avatar className={cn('rounded-lg after:rounded-lg', isLarge ? 'size-16' : 'size-9')}><AvatarFallback className={identity ? 'rounded-lg bg-neutral-500 text-white' : 'rounded-lg border border-dashed bg-transparent'}>{identity ? <UserIcon className={isLarge ? 'size-8' : 'size-5'} /> : '?'}</AvatarFallback></Avatar>}
    {account && <span className={cn('absolute -right-1.5 -bottom-1 grid place-items-center rounded-full border bg-popover text-foreground', isLarge ? 'size-6.5' : 'size-4.5')}><AccountMark account={account} className={isLarge ? 'size-4!' : 'size-3!'} /></span>}
  </span>
);
