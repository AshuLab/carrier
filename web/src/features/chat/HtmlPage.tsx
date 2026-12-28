import { useEffect, useRef, useState } from 'react';
import { useAsk } from '@/components/Ask';
import { Button } from '@/components/ui/button';
import { Spinner } from '@/components/ui/spinner';
import { pageDocument, pageHeight, pageHtml, pageLink } from '../../core/chat/pages.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { HostConnection } from '../../../../src/client/host/host.ts';

const locale = navigator.language;
export type PageOf = { host: HostConnection; sessionId: string; page: string; title: string };
/** A browser looks up the name of a site before it refuses to go there; the desktop app does not. Asked once for each page. */
const allowed = new Set<string>();

/** A page an agent wrote, apart from Carrier: its scripts run with no network and nowhere to go (docs/specs/html-pages.md). `measured` is told how tall it is, for one that does not scroll by itself. */
export function HtmlPage({ host, sessionId, page, title, measured }: PageOf & { measured?(height: number): void }) {
  const [isAllowed, setAllowed] = useState(window.carrierDesktop !== undefined || allowed.has(page));
  const [html, setHtml] = useState<string>();
  const [problem, setProblem] = useState<string>();
  const [attempt, setAttempt] = useState(0);
  const frame = useRef<HTMLIFrameElement>(null);
  const ask = useAsk();

  useEffect(() => {
    if (isAllowed === false) return;
    let isOver = false;
    pageHtml(host, sessionId, page).then((read) => isOver || setHtml(read), (error: Error) => isOver || setProblem(error.message));
    return () => void (isOver = true);
  }, [isAllowed, attempt, host, sessionId, page]);

  // nothing it says is believed: the page can say the same
  useEffect(() => {
    if (html === undefined) return;
    const follow = async (link: ReturnType<typeof pageLink>) => {
      if (link === undefined || navigator.userActivation.isActive === false) return; // no person clicked
      const isYes = await ask({ title: copy.chatPageLinkTitle(locale, { host: link.host }), detail: link.fits ? link.url : copy.chatPageLinkTooLong(locale), action: link.fits ? copy.chatPageLinkOpen(locale) : undefined });
      if (isYes !== undefined && link.fits) window.open(link.url, '_blank', 'noopener,noreferrer');
    };
    const hear = ({ source, data }: MessageEvent) => {
      const window = frame.current?.contentWindow;
      if (window == null || source !== window) return;
      if (data === 'ready') window.postMessage({ html: pageDocument(html), measures: measured !== undefined }, '*');
      if (data === 'unsafe') {
        setHtml(undefined);
        setProblem(copy.chatPageNotDrawn(locale));
      }
      if (Number.isFinite(data?.height) && data.height > 0) measured?.(pageHeight(data.height));
      if (data?.link !== undefined) void follow(pageLink(data.link));
    };
    addEventListener('message', hear);
    return () => removeEventListener('message', hear);
  }, [html]);

  if (html !== undefined) return <iframe ref={frame} src="/frame" sandbox="allow-scripts" title={title} scrolling={measured && 'no'} className="block size-full scheme-light dark:scheme-dark" />;
  return (
    <div className="flex size-full flex-col items-center justify-center gap-2 p-4 text-center text-xs text-muted-foreground">
      {isAllowed === false ? <><p className="max-w-prose">{copy.chatPageOnline(locale)}</p><Button variant="outline" size="sm" onClick={() => setAllowed(Boolean(allowed.add(page)))}>{copy.chatPageShow(locale)}</Button></>
        : problem === undefined ? <Spinner aria-label={copy.chatPageLoading(locale)} />
          : <><p>{problem}</p><Button variant="outline" size="sm" onClick={() => {
            setProblem(undefined);
            setAttempt((now) => now + 1);
          }}>{copy.pieceTryAgain(locale)}</Button></>}
    </div>
  );
}
