import { useEffect, useRef } from 'react';
import type { VoiceLevels } from '../../core/audio/levels.ts';
import { haloMotion } from '../../core/dictation/halo.ts';

const FRAME_MS = 1000 / 30;

/** The light that goes round the outside of a box while it listens, thicker and faster with the voice. What it is in is `relative`, as big as the box, and gives it its corners in `--corner`. */
export function ListeningHalo({ levels }: { levels(): VoiceLevels }) {
  const halo = useRef<HTMLSpanElement>(null);
  useEffect(() => {
    const { style, ownerDocument } = halo.current!;
    const view = ownerDocument.defaultView!; // the floating window is drawn from the page, and has its own frames
    const still = view.matchMedia('(prefers-reduced-motion: reduce)');
    const frame = haloMotion();
    let timer: ReturnType<typeof setTimeout>;
    let asked = 0;
    const draw = () => {
      const { line, turn, voice, swell } = frame(levels(), Date.now(), still.matches === false);
      for (const [name, value] of Object.entries({ line: `${line}px`, turn: `${turn}deg`, voice, swell })) style.setProperty(`--${name}`, String(value));
      timer = setTimeout(() => (asked = view.requestAnimationFrame(draw)), FRAME_MS / 2);
    };
    draw();
    return () => {
      clearTimeout(timer);
      view.cancelAnimationFrame(asked);
    };
  }, [levels]);
  return (
    <span ref={halo} aria-hidden className="halo">
      <span className="halo-ring ring-only" />
      <span className="halo-light"><span className="halo-arc ring-only" /></span>
    </span>
  );
}
