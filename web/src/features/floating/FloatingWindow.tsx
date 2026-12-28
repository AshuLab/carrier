import { useEffect, useLayoutEffect, useRef, useState, useSyncExternalStore, type ReactNode } from 'react';
import { createPortal } from 'react-dom';
import type { Calls } from '../../../../src/client/call/call.ts';
import type { Dictation } from '../../core/dictation/dictation.ts';
import type { Floating } from '../../core/floating/floating.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { FLOATING, type DesktopBridge } from '../../platform/desktop-bridge.ts';
import { CallControl } from './CallControl.tsx';
import { DictationWidget } from './DictationWidget.tsx';

type Props = { floating: Floating; calls: Calls; dictation: Dictation; preferences: PreferencesStore; send: DesktopBridge['send']; openCall: () => void };

/** What is seen over the other apps while the page is not. */
export function FloatingWindow({ floating, calls, dictation, preferences, send, openCall }: Props) {
  const { shows } = useSyncExternalStore(floating.subscribe, floating.state);
  const chosen = useSyncExternalStore(preferences.subscribe, preferences.state);
  if (shows === undefined) return null;
  const place = (size: { width: number; height: number }) => send({ do: 'float', ...floating.place(chosen), ...size });
  return (
    <Apart key={shows} place={place}>
      {shows === 'call' ? <div className="overflow-hidden rounded-[20px] border bg-popover text-popover-foreground"><CallControl {...{ calls, openCall }} showsWords={chosen['call.widget.text']} hide={floating.hideCall} /></div> : <DictationWidget dictation={dictation} looks={chosen} dismiss={floating.dismiss} send={send} />}
    </Apart>
  );
}

/** The page's own looks in the window it opened: its theme, and its styles before anything is measured. */
async function dress({ document: opened }: Window) {
  const { documentElement: root, body, head } = opened;
  root.className = document.documentElement.className;
  root.style.cssText = document.documentElement.style.cssText;
  root.style.background = body.style.background = 'transparent';
  await Promise.all([...document.querySelectorAll<HTMLLinkElement>('link[rel=stylesheet]')].map(({ href }) => new Promise((loaded) => {
    const link = Object.assign(opened.createElement('link'), { rel: 'stylesheet', href, onload: loaded, onerror: loaded });
    head.append(link);
  })));
}

/** Its own window, drawn from here and as big as what is in it, with room round it for the light of a dictation: that is how far it is from the edge of the display. */
function Apart({ place, children }: { place: (size: { width: number; height: number }) => void; children: ReactNode }) {
  const [body, setBody] = useState<HTMLElement>();
  const content = useRef<HTMLDivElement>(null);
  const placed = useRef('');
  useEffect(() => {
    const opened = window.open('about:blank', FLOATING);
    if (opened === null) return;
    let isClosed = false;
    void dress(opened).then(() => isClosed || setBody(opened.document.body));
    return () => {
      isClosed = true;
      opened.close();
    };
  }, []);
  const measure = useRef(() => {});
  measure.current = () => {
    if (content.current === null) return;
    const [width, height] = [Math.ceil(content.current.offsetWidth), Math.ceil(content.current.offsetHeight)];
    if (`${width} ${height}` === placed.current || width === 0 || height === 0) return;
    placed.current = `${width} ${height}`;
    place({ width, height });
  };
  useLayoutEffect(() => {
    if (body === undefined) return;
    measure.current();
    // what is inside changes by itself; a window that is not shown yet draws no frame, so its size is not told by the browser
    const changes = new MutationObserver(() => measure.current());
    changes.observe(body, { subtree: true, childList: true, characterData: true });
    return () => changes.disconnect();
  }, [body]);
  return body && createPortal(<div ref={content} className="w-max p-6 text-foreground"><div className="floating max-w-[540px]">{children}</div></div>, body);
}
