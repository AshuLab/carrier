import { useEffect, useRef, useState } from 'react';
import { FileCodeIcon, MinusIcon, PlusIcon } from '@/components/icons';
import { CodeText } from '@/components/CodeText';
import { Button } from '@/components/ui/button';
import { CodeBlock, CodeBlockActions, CodeBlockCopyButton, CodeBlockHeader, CodeBlockLine, CodeBlockTitle } from '@/components/ui/code-block';
import { Dialog, DialogContent, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Slider } from '@/components/ui/slider';
import { useIsDark } from '@/hooks/use-is-dark';
import { drawDiagram, type Picture } from '@/lib/diagram';
import * as copy from '../../core/copy/copy.generated.ts';
import { Code } from './Code.tsx';

const locale = navigator.language;
const LEAST = 0.1;
const MOST = 4;

/** A Mermaid diagram: drawn, with its code a click away and larger in a window. One that cannot be drawn is its code, and says so. */
export function Diagram({ source }: { source: string }) {
  const isDark = useIsDark();
  const [picture, setPicture] = useState<Picture>();
  const [isFailed, setFailed] = useState(false);
  const [showsCode, setShowsCode] = useState(false);
  const [isLarge, setLarge] = useState(false);
  useEffect(() => {
    let isOver = false;
    // while the agent writes it, only a pause draws it
    const timer = setTimeout(() => void drawDiagram(source, isDark).then((drawn) => isOver || (setPicture(drawn), setFailed(false)), () => isOver || setFailed(true)), 200);
    return () => {
      isOver = true;
      clearTimeout(timer);
    };
  }, [source, isDark]);
  if (isFailed || picture === undefined) return <div>{isFailed && <p role="status" className="mb-1 text-xs text-muted-foreground">{copy.chatDiagramFailed(locale)}</p>}<Code value={source} language="mermaid" /></div>;
  const words = copy.explorerViewSource(locale);
  return (
    <>
      <CodeBlock>
        <CodeBlockHeader>
          <CodeBlockTitle>Mermaid</CodeBlockTitle>
          <CodeBlockActions>
            <Button variant="ghost" size="icon-xs" aria-pressed={showsCode} aria-label={words} title={words} onClick={() => setShowsCode(!showsCode)}><FileCodeIcon /></Button>
            <CodeBlockCopyButton value={source} />
          </CodeBlockActions>
        </CodeBlockHeader>
        {showsCode && <CodeText>{source.split('\n').map((line, at) => <CodeBlockLine key={at}>{line}</CodeBlockLine>)}</CodeText>}
        {showsCode || <Button variant="ghost" className="h-auto w-full cursor-zoom-in justify-center p-3" aria-label={copy.pieceDrawingExpand(locale)} onClick={() => setLarge(true)}><img src={picture.address} alt="Mermaid" className="max-h-96 max-w-full" /></Button>}
      </CodeBlock>
      <Dialog open={isLarge} onOpenChange={setLarge}><DialogContent className="flex h-[85vh] flex-col sm:max-w-5xl"><Large picture={picture} /></DialogContent></Dialog>
    </>
  );
}

/** It opens as large as it fits; the slider or the wheel with ⌘ or Ctrl changes it. */
function Large({ picture }: { picture: Picture }) {
  const room = useRef<HTMLDivElement>(null);
  const [fits, setFits] = useState(1);
  const [zoom, setZoom] = useState<number>();
  useEffect(() => {
    const { clientWidth, clientHeight } = room.current!;
    setFits(Math.min(MOST, Math.max(LEAST, Math.min((clientWidth - 32) / picture.width, (clientHeight - 32) / picture.height))));
  }, [picture]);
  const shown = zoom ?? fits;
  const go = (next: number) => setZoom(Math.min(MOST, Math.max(LEAST, next)));
  useEffect(() => {
    const box = room.current!;
    const turned = (event: WheelEvent) => {
      if ((event.ctrlKey || event.metaKey) === false) return;
      event.preventDefault();
      setZoom((now) => Math.min(MOST, Math.max(LEAST, (now ?? fits) * Math.exp(-event.deltaY / 200))));
    };
    box.addEventListener('wheel', turned, { passive: false });
    return () => box.removeEventListener('wheel', turned);
  }, [fits]);
  return (
    <>
      <DialogHeader><DialogTitle>Mermaid</DialogTitle></DialogHeader>
      <div className="flex items-center gap-2">
        <Button variant="ghost" size="icon-sm" aria-label={copy.chatDiagramZoomOut(locale)} title={copy.chatDiagramZoomOut(locale)} onClick={() => go(shown / 1.25)}><MinusIcon /></Button>
        <Slider aria-label={copy.chatDiagramZoom(locale)} className="w-48" min={LEAST} max={MOST} step={0.01} value={[shown]} onValueChange={(next) => go(Array.isArray(next) ? next[0]! : (next as number))} />
        <Button variant="ghost" size="icon-sm" aria-label={copy.chatDiagramZoomIn(locale)} title={copy.chatDiagramZoomIn(locale)} onClick={() => go(shown * 1.25)}><PlusIcon /></Button>
        <span className="w-12 text-xs text-muted-foreground tabular-nums">{Math.round(shown * 100)}%</span>
        <Button variant="outline" size="sm" disabled={zoom === undefined} onClick={() => setZoom(undefined)}>{copy.chatDiagramFit(locale)}</Button>
      </div>
      <div ref={room} className="flex min-h-0 flex-1 overflow-auto rounded-lg border p-4"><img src={picture.address} alt="Mermaid" className="m-auto max-w-none shrink-0" style={{ width: picture.width * shown, height: picture.height * shown }} /></div>
    </>
  );
}
