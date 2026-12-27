import { cn } from 'cn';
import type { ReactNode } from 'react';
import { Avatar, AvatarFallback, AvatarImage } from '@/components/ui/avatar';
import { colorIndexOf, initialsOf } from '../core/projects/tile.ts';
import { PencilIcon } from './icons.tsx';
import { markOf } from './marks.ts';
import { fillOf, isColor, projectFills } from './tones.ts';

type Props = { /** Its folder, which its color comes from while nobody chose one. */ path: string; name: string; icon?: { color?: string; mark?: string }; image?: string; /** A session with no project. */ scratch?: boolean; className?: string; /** At its corner. */ children?: ReactNode };

/** A project: its picture, or its mark or its letters on its color. It says nothing by itself: the words beside it do. */
export function ProjectTile({ path, name, icon, image, scratch = false, className, children }: Props) {
  const Mark = scratch ? PencilIcon : markOf(icon?.mark);
  const color = isColor(icon?.color) ? fillOf(icon.color) : projectFills[colorIndexOf(path, projectFills.length)];
  return (
    <Avatar className={cn('rounded-lg after:rounded-lg', scratch && 'after:border-dashed after:border-muted-foreground/60', className)}>
      {image && scratch === false && <AvatarImage src={image} alt="" className="rounded-lg" />}
      <AvatarFallback aria-hidden className={cn('rounded-lg text-xs font-semibold', scratch ? 'bg-transparent' : 'text-white')} style={scratch ? undefined : { backgroundColor: color }}>
        {Mark ? <Mark className="size-4!" /> : initialsOf(name)}
      </AvatarFallback>
      {children}
    </Avatar>
  );
}
