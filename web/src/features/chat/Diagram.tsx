import { useEffect, useState } from 'react';
import { CodePanel } from '@/components/CodePanel';
import { CodeText } from '@/components/CodeText';
import { Segmented } from '@/components/Segmented';
import { MaximizeIcon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { CodeBlockLine } from '@/components/ui/code-block';
import { usePageLook } from '@/hooks/use-page-look';
import { drawDiagram, type Picture } from '@/lib/diagram';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { Code } from './Code.tsx';
import { LargeDiagram } from './LargeDiagram.tsx';

const locale = navigator.language;

/** A Mermaid diagram: drawn in the colors of the page, with its code a click away and larger in a window. One that cannot be drawn is its code, and says so. */
export function Diagram({ source }: { source: string }) {
  const look = usePageLook();
  const [picture, setPicture] = useState<Picture>();
  const [isFailed, setFailed] = useState(false);
  const [shows, setShows] = useState<'drawing' | 'code'>('drawing');
  const [isLarge, setLarge] = useState(false);
  useEffect(() => {
    let isOver = false;
    // while the agent writes it, only a pause draws it
    const timer = setTimeout(() => void drawDiagram(source).then((drawn) => isOver || (setPicture(drawn), setFailed(false)), () => isOver || setFailed(true)), 200);
    return () => {
      isOver = true;
      clearTimeout(timer);
    };
  }, [source, look]);
  if (isFailed || picture === undefined) return <Code value={source} language="mermaid" note={isFailed && <span role="status" className="truncate text-xs text-amber-700 dark:text-amber-400">{copy.chatDiagramFailed(locale)}</span>} />;
  const expand = copy.pieceDrawingExpand(locale);
  return (
    <>
      <CodePanel
        title="Mermaid" copies={source}
        actions={<>
          <Segmented<'drawing' | 'code'> isQuiet label="Mermaid" value={shows} choose={setShows} choices={[{ value: 'drawing', words: copy.pieceDrawingShow(locale) }, { value: 'code', words: copy.pieceDrawingCode(locale) }]} />
          <Button variant="ghost" size="icon-xs" aria-label={expand} title={expand} onClick={() => setLarge(true)}><MaximizeIcon /></Button>
        </>}
      >
        {shows === 'code' ? <CodeText>{source.split('\n').map((line, at) => <CodeBlockLine key={at}>{line}</CodeBlockLine>)}</CodeText> : (
          <Button variant="ghost" className="h-auto w-full cursor-zoom-in justify-center rounded-none p-3.5 hover:bg-transparent! active:translate-y-0!" aria-label={expand} onClick={() => setLarge(true)}><img src={picture.address} alt="Mermaid" className="max-h-105 max-w-full" /></Button>
        )}
      </CodePanel>
      {isLarge && <LargeDiagram picture={picture} close={() => setLarge(false)} />}
    </>
  );
}
