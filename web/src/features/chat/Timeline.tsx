import { cn } from 'cn';
import { useEffect, useRef, useState } from 'react';
import { Button } from '@/components/ui/button';
import { useMessageScroller, useMessageScrollerVisibility } from '@/components/ui/message-scroller';
import type { TurnMarker } from '../../core/chat/turn-markers.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';

const PITCH = 11;
const ENDS = 22;
/** The longest is the one under the pointer, and its neighbours follow it in a bell. */
const widthOf = (away: number | undefined) => (away === undefined ? 14 : 14 + 12 * Math.exp((-away * away) / 6));

/** A mark for each turn at the left edge of a long conversation: the ones on screen stand out, pointing at one says what it was and pressing it goes there. */
export function Timeline({ markers }: { markers: TurnMarker[] }) {
  const { scrollToMessage } = useMessageScroller();
  const { visibleMessageIds } = useMessageScrollerVisibility();
  const column = useRef<HTMLElement>(null);
  const [isOpen, setOpen] = useState(false);
  const [under, setUnder] = useState<number>();
  const [said, setSaid] = useState<TurnMarker>(); // stays while its card fades
  const visible = new Set(visibleMessageIds);
  const first = markers.findIndex(({ rows }) => rows.some((row) => visible.has(row)));
  useEffect(() => {
    const { current } = column;
    if (first >= 0 && current) current.scrollTop = ENDS + (first + 0.5) * PITCH - current.clientHeight / 2;
  }, [first]);
  const point = (at: number) => {
    setOpen(true);
    setUnder(at);
    setSaid(markers[at]);
  };
  const leave = () => {
    setOpen(false);
    setUnder(undefined);
  };
  return (
    <div className="absolute top-1/2 left-0 z-10 hidden -translate-y-1/2 md:block" onMouseLeave={leave}>
      <nav ref={column} aria-label={copy.chatTimelineLabel(navigator.language)} className="flex max-h-60 w-9.5 flex-col overflow-y-auto scroll-smooth mask-y-from-84% py-5.5 [scrollbar-width:none] motion-reduce:scroll-auto" onMouseEnter={() => setOpen(true)}>
        {markers.map(({ id, title, rows }, at) => {
          const isCurrent = rows.some((row) => visible.has(row));
          return (
            <Button key={id} variant="ghost" aria-label={title} aria-current={isCurrent || undefined} className="group/tick h-2.75 w-full cursor-pointer justify-start rounded-none border-0 p-0 pl-3 hover:bg-transparent focus-visible:ring-0 dark:hover:bg-transparent" onMouseEnter={() => point(at)} onFocus={() => point(at)} onBlur={leave} onClick={() => scrollToMessage(id)}>
              <span
                className={cn('h-[2.5px] rounded-full transition-[width,background-color] duration-220 ease-[cubic-bezier(0.3,1.4,0.5,1)] motion-reduce:transition-none', isCurrent ? 'bg-primary' : at === under ? 'bg-foreground/70' : 'bg-foreground/28', 'group-focus-visible/tick:ring-2 group-focus-visible/tick:ring-ring')}
                style={{ width: isOpen ? widthOf(under === undefined ? undefined : at - under) : 7 }}
              />
            </Button>
          );
        })}
      </nav>
      <div aria-hidden className={cn('pointer-events-none absolute top-1/2 left-full ml-2 w-80 -translate-y-1/2 rounded-2xl border border-foreground/10 bg-popover px-4 py-3.5 text-popover-foreground shadow-lg transition-opacity duration-150', under === undefined && 'opacity-0')}>
        <p className="line-clamp-2 text-sm font-semibold wrap-anywhere">{said?.title}</p>
        {said?.preview && <p className="mt-2 line-clamp-4 text-[0.8125rem] text-foreground/72 wrap-anywhere">{said.preview}</p>}
      </div>
    </div>
  );
}
