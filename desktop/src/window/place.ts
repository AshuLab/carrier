import type { FloatingPlace } from '../../../web/src/platform/desktop-bridge.ts';

type Size = { width: number; height: number };
export type Area = Size & { x: number; y: number };
const MARGIN = 24;

const within = (value: number, from: number, to: number) => Math.min(Math.max(value, from), Math.max(from, to));

/** Where the person left it: its centre as a share of the display's width, the edge it hangs from, and how far it is from it. It holds on another display and for another size. */
type Spot = { across: number; edge: 'top' | 'bottom'; gap: number };
function spotOf(text: string): Spot | undefined {
  const [, across, edge, gap] = /^(0(?:\.\d+)?|1(?:\.0+)?),(top|bottom),(\d+(?:\.\d+)?)$/.exec(text) ?? [];
  return across === undefined ? undefined : { across: Number(across), edge: edge as Spot['edge'], gap: Number(gap) };
}

/** The spot of a window that was dragged, as it is kept: `0.5,bottom,24`. */
export function spotText(window: Area, area: Area): string {
  const across = area.width > 0 ? (window.x + window.width / 2 - area.x) / area.width : 0.5;
  const isHigh = window.y + window.height / 2 <= area.y + area.height / 2;
  const gap = isHigh ? window.y - area.y : area.y + area.height - window.y - window.height;
  return `${within(across, 0, 1).toFixed(4)},${isHigh ? 'top' : 'bottom'},${Math.max(0, Math.round(gap))}`;
}

/** Where the floating window goes in what a display leaves free: where it was dragged to, or the corner or the edge that was chosen. Never outside. */
export function placeIn(area: Area, { width, height }: Size, at: FloatingPlace, spot = ''): Area {
  const dragged = spotOf(spot);
  const across = at.endsWith('Left') ? 0 : at.endsWith('Right') ? 1 : 0.5;
  const { across: share, edge, gap } = dragged ?? { across, edge: at.startsWith('top') ? 'top' : 'bottom', gap: MARGIN };
  const room = dragged || across === 0.5 ? 0 : MARGIN;
  const x = within(area.x + share * area.width - width / 2, area.x + room, area.x + area.width - room - width);
  const y = within(edge === 'top' ? area.y + gap : area.y + area.height - gap - height, area.y, area.y + area.height - height);
  return { x: Math.round(x), y: Math.round(y), width, height };
}
