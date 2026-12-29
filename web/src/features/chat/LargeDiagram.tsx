import { useEffect, useRef, useState, type KeyboardEvent } from 'react';
import { MinusIcon, PlusIcon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogTitle } from '@/components/ui/dialog';
import { Slider } from '@/components/ui/slider';
import type { Picture } from '@/lib/diagram';
import * as copy from '../../../../src/client/copy/copy.generated.ts';

const locale = navigator.language;
const LEAST = 0.1;
const MOST = 4;
const STEP = 1.25;
const within = (zoom: number) => Math.min(MOST, Math.max(LEAST, zoom));

/** A diagram in a window: it opens as large as it fits, and the buttons, the slider, ⌘ + and −, a pinch or the wheel with ⌘ or Ctrl change it. */
export const LargeDiagram = ({ picture, close }: { picture: Picture; close(): void }) => (
  <Dialog open onOpenChange={(isOpen) => isOpen || close()}><DialogContent className="h-[88vh] sm:max-w-6xl"><Zoomed picture={picture} /></DialogContent></Dialog>
);

function Zoomed({ picture }: { picture: Picture }) {
  const room = useRef<HTMLDivElement>(null);
  const [fits, setFits] = useState(1);
  const [zoom, setZoom] = useState<number>();
  useEffect(() => {
    const fit = () => {
      const { clientWidth, clientHeight } = room.current!;
      setFits(within(Math.min(2, (clientWidth - 48) / picture.width, (clientHeight - 48) / picture.height)));
    };
    const follow = new ResizeObserver(fit);
    follow.observe(room.current!);
    return () => follow.disconnect();
  }, [picture]);
  const shown = zoom ?? fits;
  useEffect(() => {
    const box = room.current!;
    const turned = (event: WheelEvent) => {
      if ((event.ctrlKey || event.metaKey) === false) return;
      event.preventDefault();
      setZoom((now) => within((now ?? fits) * Math.exp(-event.deltaY / 200)));
    };
    box.addEventListener('wheel', turned, { passive: false });
    return () => box.removeEventListener('wheel', turned);
  }, [fits]);
  const press = (event: KeyboardEvent) => {
    if ((event.metaKey || event.ctrlKey) === false) return;
    const next = { '=': within(shown * STEP), '+': within(shown * STEP), '-': within(shown / STEP), 0: undefined };
    if (event.key in next === false) return;
    event.preventDefault();
    setZoom(next[event.key as keyof typeof next]);
  };
  return (
    <div className="flex min-h-0 flex-col gap-3" onKeyDown={press}>
      <DialogTitle className="sr-only">Mermaid</DialogTitle>
      <div className="flex items-center gap-2 pr-8">
        <Button variant="ghost" size="icon-sm" aria-label={copy.chatDiagramZoomOut(locale)} title={copy.chatDiagramZoomOut(locale)} onClick={() => setZoom(within(shown / STEP))}><MinusIcon /></Button>
        <Slider aria-label={copy.chatDiagramZoom(locale)} className="w-60" min={LEAST} max={MOST} step={0.01} value={[shown]} onValueChange={(next) => setZoom(within(Array.isArray(next) ? next[0]! : (next as number)))} />
        <Button variant="ghost" size="icon-sm" aria-label={copy.chatDiagramZoomIn(locale)} title={copy.chatDiagramZoomIn(locale)} onClick={() => setZoom(within(shown * STEP))}><PlusIcon /></Button>
        <span className="w-12 text-xs text-muted-foreground tabular-nums">{Math.round(shown * 100)}%</span>
        <Button variant="secondary" size="sm" disabled={zoom === undefined} onClick={() => setZoom(undefined)}>{copy.chatDiagramFit(locale)}</Button>
      </div>
      <div ref={room} className="flex min-h-0 flex-1 overflow-auto rounded-lg border bg-background p-6"><img src={picture.address} alt="Mermaid" className="m-auto max-w-none shrink-0" style={{ width: picture.width * shown, height: picture.height * shown }} /></div>
    </div>
  );
}
