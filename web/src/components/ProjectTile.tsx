import { cn } from 'cn';
import type { CSSProperties } from 'react';
import { Avatar, AvatarFallback, AvatarImage } from '@/components/ui/avatar';
import { colorIndexOf, initialsOf } from '../core/projects/tile.ts';
import { PencilIcon } from './icons.tsx';
import { markOf } from './marks.ts';
import { fillOf, isColor, projectFills } from './tones.ts';
import { WorkingRing, type Turning } from './WorkingRing.tsx';

type Props = {
  /** Its folder, which its color comes from while nobody chose one. */
  path: string;
  name: string;
  icon?: { color?: string; mark?: string };
  image?: string;
  /** A session with no project. */
  scratch?: boolean;
  /** Of a row of a list: grey until its row (`group/row` or a `SidebarMenuButton`) is pointed at or is the open one. */
  isQuiet?: boolean;
  /** What its agent is doing, as a light round it. */
  turning?: Turning;
  className?: string;
};

const quiet = {
  fill: 'bg-foreground/10 text-muted-foreground transition-colors group-hover/row:bg-(--tile) group-hover/row:text-white group-hover/menu-button:bg-(--tile) group-hover/menu-button:text-white group-data-active/menu-button:bg-(--tile) group-data-active/menu-button:text-white',
  image: 'opacity-70 grayscale transition group-hover/row:opacity-100 group-hover/row:grayscale-0 group-hover/menu-button:opacity-100 group-hover/menu-button:grayscale-0 group-data-active/menu-button:opacity-100 group-data-active/menu-button:grayscale-0',
};

/** A project: its picture, or its mark or its letters on its color. It says nothing by itself: the words beside it do. */
export function ProjectTile({ path, name, icon, image, scratch = false, isQuiet = false, turning, className }: Props) {
  const Mark = scratch ? PencilIcon : markOf(icon?.mark);
  const color = isColor(icon?.color) ? fillOf(icon.color) : projectFills[colorIndexOf(path, projectFills.length)];
  return (
    <Avatar className={cn('rounded-lg after:rounded-lg', scratch && 'after:border-dashed after:border-muted-foreground/60', className)}>
      {image && scratch === false && <AvatarImage src={image} alt="" className={cn('rounded-lg', isQuiet && quiet.image)} />}
      <AvatarFallback aria-hidden className={cn('rounded-lg text-xs font-semibold', scratch ? 'bg-transparent' : isQuiet ? quiet.fill : 'bg-(--tile) text-white')} style={{ '--tile': color } as CSSProperties}>
        {Mark ? <Mark className="size-4!" /> : initialsOf(name)}
      </AvatarFallback>
      {turning && <WorkingRing is={turning} />}
    </Avatar>
  );
}
