import { cn } from 'cn';
import { useContext, type CSSProperties } from 'react';
import { UserIcon } from '@/components/icons';
import { AccountMark } from '@/components/AccountMark';
import { projectFills } from '@/components/tones';
import { Avatar, AvatarFallback, AvatarImage } from '@/components/ui/avatar';
import { colorIndexOf, initialsOf } from '../../../core/projects/tile.ts';
import { identityKey, type Identity } from '../../../core/settings/identities.ts';
import { SignerPictures } from './signer-pictures.ts';

type Props = { /** Absent when there is none, or it is not there. */ identity?: Identity; /** What the role runs on, at the corner. */ account?: { name: string; harness: string; icon?: string; color?: string }; /** At the top of a screen. */ isLarge?: boolean };

const initials = (bot: string) => initialsOf(bot.split(/[^\p{L}\p{N}]+/u).filter(Boolean).slice(0, 2).join(' '));

/** Who a role signs as: its picture on GitHub, and while there is none the letters of its bot on its color, or a person for the login of this machine. */
export function SignerAvatar({ identity, account, isLarge }: Props) {
  const picture = useContext(SignerPictures).get(identity ? identityKey(identity) : '');
  const corner = isLarge ? 'rounded-2xl' : 'rounded-lg';
  const look = identity === undefined ? 'border border-dashed bg-transparent' : identity.kind === 'gh' ? 'bg-neutral-500 text-white' : 'bg-(--tile) font-semibold text-white';
  return (
    <span className="relative">
      <Avatar className={cn(isLarge ? 'size-16 after:rounded-2xl' : 'size-9 after:rounded-lg', corner)}>
        {picture && <AvatarImage src={picture} alt="" className={corner} />}
        <AvatarFallback className={cn(corner, look, isLarge && 'text-xl')} style={identity?.kind === 'forge' ? { '--tile': projectFills[colorIndexOf(identity.agent, projectFills.length)] } as CSSProperties : undefined}>
          {identity === undefined ? '?' : identity.kind === 'gh' ? <UserIcon className={isLarge ? 'size-8' : 'size-5'} /> : initials(identity.agent)}
        </AvatarFallback>
      </Avatar>
      {account && <span className={cn('absolute -right-1.5 -bottom-1 grid place-items-center rounded-full border bg-popover text-foreground', isLarge ? 'size-6.5' : 'size-4.5')}><AccountMark account={account} className={isLarge ? 'size-4!' : 'size-3!'} /></span>}
    </span>
  );
}
