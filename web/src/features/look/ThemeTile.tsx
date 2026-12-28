import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { tileColors, type Scheme, type Theme } from '../../core/preferences/themes.ts';

const locale = navigator.language;
const GAP = 1.75;
const WIDTH = (100 - 7.5 * GAP) / 8.5;
const TALL = 1.1547; // a hexagon with its point up, by its width

/** A hexagon with its corners rounded. */
function hexagon(x: number, y: number, width: number): string {
  const height = width * TALL;
  const corners = [[x + width / 2, y], [x + width, y + height / 4], [x + width, y + (height * 3) / 4], [x + width / 2, y + height], [x, y + (height * 3) / 4], [x, y + height / 4]] as const;
  const toward = (from: readonly [number, number], to: readonly [number, number]) => `${from[0] + (to[0] - from[0]) * 0.22} ${from[1] + (to[1] - from[1]) * 0.22}`;
  return `${corners.map((corner, at) => `${at === 0 ? 'M' : 'L'}${toward(corner, corners.at(at - 1)!)}Q${corner.join(' ')} ${toward(corner, corners[(at + 1) % 6]!)}`).join('')}Z`;
}

/** A theme as a small card with every color it gives: text and a selection on its window, a prompt on its sidebar, its accent, and the sixteen of its terminal. */
export function ThemeTile({ theme, scheme }: { theme: Theme; scheme: Scheme }) {
  const { window, sidebar, accent, ink, sidebarInk, selection, selectionInk, palette } = tileColors(theme, scheme);
  const [first, ...rest] = copy.pieceThemeSample(locale);
  return (
    <span aria-hidden className="flex flex-col gap-2 rounded-lg border border-foreground/20 p-2.5" style={{ backgroundColor: window }}>
      <span className="flex items-center gap-2">
        <span className="text-lg leading-none font-semibold" style={{ color: ink }}>{first}<span className="rounded-xs px-0.5" style={{ backgroundColor: selection, color: selectionInk }}>{rest}</span></span>
        <span className="flex items-center gap-0.5 rounded-md px-1.5 py-1 font-mono text-xs leading-none font-bold" style={{ backgroundColor: sidebar, color: sidebarInk }}>~/<i className="h-3 w-1.5 rounded-[1px]" style={{ backgroundColor: accent }} /></span>
        <svg viewBox="0 0 25 29" className="ml-auto h-6 shrink-0"><path d={hexagon(0, 0, 25)} fill={accent} /></svg>
      </span>
      <svg viewBox={`0 0 100 ${WIDTH * TALL * 1.75 + GAP}`} className="w-full stroke-foreground/30" strokeWidth={0.3}>
        {palette.map((color, at) => {
          const row = Math.floor(at / 8);
          return <path key={at} fill={color} d={hexagon((at % 8) * (WIDTH + GAP) + (row * (WIDTH + GAP)) / 2, row * (WIDTH * TALL * 0.75 + GAP * 0.866), WIDTH)} />;
        })}
      </svg>
    </span>
  );
}
