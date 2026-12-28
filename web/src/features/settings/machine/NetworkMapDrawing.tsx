import { cn } from 'cn';
import { useEffect, useRef, useState, type CSSProperties } from 'react';
import { MonitorSmartphoneIcon, OctagonPauseIcon, ServerIcon } from '@/components/icons';
import { markOf } from '@/components/marks';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { flows, MAP_WIDTH, mapLayout, needsAttention, type Box, type Machine, type MapLink, type NetworkMap } from '../../../core/machine/network-map.ts';
import { CarrierMark } from '../../shell/CarrierMark.tsx';

const locale = navigator.language;
const strokes: Record<MapLink, { color: string; dash?: string }> = {
  incoming: { color: 'text-primary' }, outgoing: { color: 'text-teal-600 dark:text-teal-400' }, down: { color: 'text-muted-foreground', dash: '4 4' }, blocked: { color: 'text-destructive', dash: '4 4' }, seen: { color: 'text-muted-foreground', dash: '1 5' },
};
const linkWords: Record<MapLink, string> = { incoming: copy.serverMapIn(locale), outgoing: copy.serverMapOut(locale), down: copy.serversReachUnreachable(locale), blocked: copy.serverMapBlocked(locale), seen: copy.serverDevicesRecent(locale) };
const place = ({ x, y, width, height }: Box): CSSProperties => ({ left: x, top: y, width, height });

export type MachineLook = { name: string; note: string; icon?: string; tint?: CSSProperties };
type Props = { map: NetworkMap; isShared: boolean; picked?: string; pick(id: string | undefined): void; lookOf(machine: Machine): MachineLook; /** Goes to the list of a column that has more. */ more(side: 'left' | 'right'): void };

/** The machines around this one, each with a line from who connects (a ring) to who accepts (a dot). */
export function NetworkMapDrawing({ map, isShared, picked, pick, lookOf, more }: Props) {
  const frame = useRef<HTMLDivElement>(null);
  const [room, setRoom] = useState(MAP_WIDTH);
  useEffect(() => {
    const sizes = new ResizeObserver(([entry]) => setRoom(entry!.contentRect.width));
    sizes.observe(frame.current!);
    return () => sizes.disconnect();
  }, []);
  const width = Math.max(room, MAP_WIDTH);
  const layout = mapLayout(map, width);
  const { left, right, bottom, moreLeft, moreRight } = map;
  const isNobody = { left: left.length + bottom.length === 0, right: right.length + bottom.length === 0 };
  return (
    <div className="flex flex-col gap-3 p-4">
      <div ref={frame} className="overflow-x-auto">
        <div className="relative" style={{ width, height: layout.height }}>
          <svg aria-hidden className="absolute inset-0 size-full fill-none">
            {layout.lines.map(({ machine, link, from, to, path }) => {
              const { color, dash } = strokes[link];
              return (
                <g key={`${machine} ${link}`} className={cn('stroke-current', color, picked !== undefined && picked !== machine && 'opacity-20')} strokeWidth={1.5}>
                  <path d={path} strokeDasharray={dash} strokeLinecap="round" />
                  {flows(link) && <path d={path} strokeWidth={5} strokeLinecap="round" strokeDasharray="0.1 40" className="animate-[flow_1.6s_linear_infinite] motion-reduce:hidden" />}
                  {link !== 'blocked' && link !== 'seen' && <><circle cx={from.x} cy={from.y} r={3} className="fill-card" /><circle cx={to.x} cy={to.y} r={3.5} className="fill-current stroke-none" /></>}
                </g>
              );
            })}
          </svg>
          {([['left', layout.leftColumn, linkWords.incoming, isShared ? copy.serverMapNobody(locale) : copy.serverMapClosed(locale)], ['right', layout.rightColumn, linkWords.outgoing, copy.serverMapNoHosts(locale)]] as const).map(([side, column, title, nobody]) => (
            <div key={side} className="absolute flex flex-col text-center text-xs text-muted-foreground" style={{ ...place(column), top: 0, height: column.y + column.height }}>
              <h3 className="font-medium">{title}</h3>
              {isNobody[side] && <p className="m-auto">{nobody}</p>}
            </div>
          ))}
          <Button variant="secondary" className="absolute flex-col gap-0.5 rounded-lg" style={place(layout.center)} aria-pressed={picked === undefined} onClick={() => pick(undefined)}>
            <CarrierMark className={cn('mb-1 h-5', isShared || 'opacity-50')} />
            {copy.serversThisMac(locale)}
            {isShared || <span className="text-xs font-normal text-muted-foreground">{copy.serverMapClientOnly(locale)}</span>}
          </Button>
          {[...left, ...right, ...bottom].map((machine) => (
            <MachineBox key={machine.id} machine={machine} look={lookOf(machine)} isCompact={layout.isCompact && layout.boxes.get(machine.id)!.height < 50} isPicked={machine.id === picked} isAside={picked !== undefined && machine.id !== picked} style={place(layout.boxes.get(machine.id)!)} press={() => pick(machine.id === picked ? undefined : machine.id)} />
          ))}
          {layout.moreLeft && <Button variant="ghost" size="sm" className="absolute" style={place(layout.moreLeft)} onClick={() => more('left')}>{copy.serverMapMore(locale, { count: moreLeft })}</Button>}
          {layout.moreRight && <Button variant="ghost" size="sm" className="absolute" style={place(layout.moreRight)} onClick={() => more('right')}>{copy.serverMapMore(locale, { count: moreRight })}</Button>}
        </div>
      </div>
      <ul className="flex flex-wrap justify-center gap-x-4 gap-y-1 text-xs text-muted-foreground">
        {(Object.keys(strokes) as MapLink[]).map((link) => (
          <li key={link} className="flex items-center gap-1.5"><svg aria-hidden className={cn('h-2.5 w-5.5 stroke-current', strokes[link].color)}><line x1={1} y1={5} x2={21} y2={5} strokeWidth={1.5} strokeLinecap="round" strokeDasharray={strokes[link].dash} /></svg>{linkWords[link]}</li>
        ))}
        <li className="flex items-center gap-1.5"><span aria-hidden className="h-2.5 w-4 rounded-xs border-[1.5px] border-amber-500" />{copy.serverMapNeedsYouLegend(locale)}</li>
      </ul>
    </div>
  );
}

type BoxProps = { machine: Machine; look: MachineLook; isCompact: boolean; isPicked: boolean; isAside: boolean; style: CSSProperties; press(): void };
function MachineBox({ machine, look: { name, note, icon, tint }, isCompact, isPicked, isAside, style, press }: BoxProps) {
  const Mark = machine.host ? (markOf(icon) ?? ServerIcon) : machine.blocked ? OctagonPauseIcon : MonitorSmartphoneIcon;
  const waits = machine.host !== undefined && machine.host.isDown === false && machine.host.needsYou > 0;
  return (
    <Button variant="secondary" title={`${name} · ${note}`} aria-pressed={isPicked} className={cn('absolute justify-start gap-2 text-left', waits && 'border-amber-500', isPicked && 'border-primary', isAside && 'opacity-35')} style={{ ...style, ...tint }} onClick={press}>
      <Mark className={cn('shrink-0 text-muted-foreground', tint && 'text-(--tint-text) dark:text-(--tint-text-dark)')} />
      <span className="flex min-w-0 flex-col">
        <span className="truncate">{name}</span>
        <span className={cn('truncate text-xs font-normal text-muted-foreground', needsAttention(machine) && 'text-amber-600 dark:text-amber-500', isCompact && 'sr-only')}>{note}</span>
      </span>
    </Button>
  );
}
