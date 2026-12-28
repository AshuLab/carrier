import { cn } from 'cn';
import { useEffect, useLayoutEffect, useRef, useState } from 'react';
import * as copy from '../../../../src/client/copy/copy.generated.ts';

const [WIDTH, HEIGHT, PITCH, FADE, REACH] = [18, 76, 8, 16, 12];
const ROOM_FOR_WORDS = 100;
const locale = navigator.language;

/** Beside the box while the messages sent before are walked: which one is in it, the newest at the bottom. `nudges` counts the times there was no older one. */
export function HistoryRail({ back, of, nudges }: { back: number; of: number; nudges: number }) {
  const [isSaid, setSaid] = useState(true);
  const [hasRoom, setRoom] = useState(false);
  const rail = useRef<HTMLDivElement>(null);
  useLayoutEffect(() => {
    const leftOf = (element: Element | null | undefined) => element?.getBoundingClientRect().left ?? 0;
    setRoom(leftOf(rail.current) - leftOf(rail.current?.closest('main')) >= ROOM_FOR_WORDS);
  }, []);
  useEffect(() => {
    setSaid(true);
    const later = setTimeout(() => setSaid(false), 1500);
    return () => clearTimeout(later);
  }, [back]);
  const at = of - 1 - back;
  const content = of * PITCH + 2 * FADE;
  const centre = FADE + (at + 0.5) * PITCH;
  const offset = content <= HEIGHT ? (content - HEIGHT) / 2 : Math.min(Math.max(centre - HEIGHT / 2, 0), content - HEIGHT);
  const from = Math.max(0, at - REACH);
  return (
    <div key={nudges} ref={rail} aria-hidden className={cn('pointer-events-none absolute top-1/2 right-full mr-1.5 h-19 w-4.5 -translate-y-1/2 fade-in', nudges > 0 ? 'animate-[nudge_270ms_ease-out] motion-reduce:animate-none' : 'animate-in')}>
      <div className="relative h-full overflow-hidden mask-y-from-79%">
        {Array.from({ length: Math.min(of - 1, at + REACH) - from + 1 }, (_, index) => from + index).map((tick) => (
          <span
            key={tick}
            className={cn('absolute right-0 h-[2.5px] rounded-full transition-[width,top,background-color] duration-250 motion-reduce:transition-none', tick === at ? 'bg-primary' : 'bg-foreground/28')}
            style={{ width: 7 + (WIDTH - 7) * Math.exp(-((tick - at) ** 2) / 5), top: FADE + (tick + 0.5) * PITCH - offset - 1.25 }}
          />
        ))}
      </div>
      <span className={cn('absolute right-full mr-2.5 -translate-y-1/2 text-[0.6875rem] font-medium whitespace-nowrap text-primary tabular-nums transition-[opacity,top] duration-250', (isSaid && hasRoom) || 'opacity-0')} style={{ top: centre - offset }}>{placeWords(back)}</span>
    </div>
  );
}
export const placeWords = (back: number) => (back === 0 ? copy.chatRecallLatest(locale) : copy.chatRecallBack(locale, { count: back }));
