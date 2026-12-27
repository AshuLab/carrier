import { useEffect, useLayoutEffect, useRef, useState, useSyncExternalStore, type CSSProperties, type ReactNode } from 'react';
import { createPortal } from 'react-dom';
import type { Calls } from '../../core/call/call.ts';
import type { Dictation } from '../../core/dictation/dictation.ts';
import type { Floating } from '../../core/floating/floating.ts';
import type { PreferencesStore } from '../../core/preferences/preferences.ts';
import { FLOATING, type DesktopBridge } from '../../platform/desktop-bridge.ts';
import { CallControl } from './CallControl.tsx';
import { DictationWidget } from './DictationWidget.tsx';

type Props = { floating: Floating; calls: Calls; dictation: Dictation; preferences: PreferencesStore; locale: string; send: DesktopBridge['send']; openCall: () => void };

/** What is seen over the other apps while the page is not. */
export function FloatingWindow({ floating, calls, dictation, preferences, locale, send, openCall }: Props) {
  const { shows } = useSyncExternalStore(floating.subscribe, floating.state);
  const chosen = useSyncExternalStore(preferences.subscribe, preferences.state);
  if (shows === undefined) return null;
  const place = (size: { width: number; height: number }) => send({ do: 'float', ...floating.place(chosen), ...size });
  return (
    <Apart key={shows} place={place}>
      {shows === 'call' ? <CallControl {...{ calls, locale, openCall }} showsWords={chosen['call.widget.text']} hide={floating.hideCall} /> : <DictationWidget {...{ dictation, locale }} showsText={chosen['dictation.widget.preview']} dismiss={floating.dismiss} />}
    </Apart>
  );
}

// the app moves the window by what drags it, and the buttons are not that
const box = { width: 'max-content', maxWidth: 540, background: 'Canvas', WebkitAppRegion: 'drag' } as CSSProperties;

/** Its own window, drawn from here and as big as what is in it. */
function Apart({ place, children }: { place: (size: { width: number; height: number }) => void; children: ReactNode }) {
  const [body, setBody] = useState<HTMLElement>();
  const content = useRef<HTMLDivElement>(null);
  const placed = useRef('');
  useEffect(() => {
    const opened = window.open('about:blank', FLOATING);
    if (opened === null) return;
    opened.document.body.style.margin = '0';
    setBody(opened.document.body);
    return () => opened.close();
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
  return body && createPortal(<div ref={content} style={box}>{children}</div>, body);
}
