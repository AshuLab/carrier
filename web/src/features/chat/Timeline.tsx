import { HoverCard, HoverCardContent, HoverCardTrigger } from '@/components/ui/hover-card';
import { useMessageScroller, useMessageScrollerVisibility } from '@/components/ui/message-scroller';
import type { TurnMarker } from '../../core/chat/turn-markers.ts';
import * as copy from '../../core/copy/copy.generated.ts';

/** A mark for each turn at the left edge of a long conversation: the ones on screen stand out, pointing at one says what it was and pressing it goes there. */
export function Timeline({ markers }: { markers: TurnMarker[] }) {
  const { scrollToMessage } = useMessageScroller();
  const { visibleMessageIds } = useMessageScrollerVisibility();
  const visible = new Set(visibleMessageIds);
  return (
    <nav aria-label={copy.chatTimelineLabel(navigator.language)} className="group/timeline absolute top-1/2 left-0 z-10 hidden max-h-60 w-10 -translate-y-1/2 overflow-y-auto [scrollbar-width:none] md:block">
      {markers.map(({ id, title, preview, rows }) => (
        <HoverCard key={id}>
          <HoverCardTrigger delay={100} closeDelay={0} render={<button type="button" aria-label={title} aria-current={rows.some((row) => visible.has(row)) || undefined} className="group/tick flex h-3 w-full cursor-pointer items-center pl-3 outline-none" onClick={() => scrollToMessage(id)} />}>
            <span className="h-0.5 w-2 rounded-full bg-foreground/30 transition-[width] group-hover/timeline:w-3.5 group-hover/tick:w-6! group-hover/tick:bg-foreground/70 group-focus-visible/tick:w-6 group-focus-visible/tick:bg-ring group-aria-current/tick:bg-primary motion-reduce:transition-none" />
          </HoverCardTrigger>
          <HoverCardContent side="right" className="w-80"><p className="line-clamp-2 font-medium wrap-anywhere">{title}</p>{preview && <p className="mt-1 line-clamp-4 text-muted-foreground wrap-anywhere">{preview}</p>}</HoverCardContent>
        </HoverCard>
      ))}
    </nav>
  );
}
