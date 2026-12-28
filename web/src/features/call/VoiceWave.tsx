import { cn } from 'cn';
import { useEffect, useRef, type ReactNode } from 'react';
import { SILENCE, type VoiceNow } from '../../../../src/client/audio/bands.ts';

const [STEP, THICK, HEIGHT, AIR] = [5, 3, 24, 6];
/** Between two drawings while a voice sounds, and while none does. */
const [FAST, SLOW] = [1000 / 30, 1000 / 8];
const BREATH = 1600;

/** A voice that opens to both sides of `children`, each bar with its own band: the low by the middle and the high at the ends. The agent's is drawn in the accent, and the person's in the color of the text. */
export function VoiceWave({ sound, waits, isDimmed, children }: { sound(): VoiceNow; /** The person waits for something: the bars breathe. */ waits: boolean; isDimmed: boolean; children: ReactNode }) {
  const canvas = useRef<HTMLCanvasElement>(null);
  const middle = useRef<HTMLSpanElement>(null);
  useEffect(() => {
    const context = canvas.current!.getContext('2d')!;
    let levels = SILENCE.bands;
    let isAgent = false;
    let timer: ReturnType<typeof setTimeout>;
    let frame = 0;
    const draw = () => {
      const now = sound();
      if (now.bands.some((band) => band > 0.05)) isAgent = now.isAgent;
      levels = levels.map((level, at) => Math.max(now.bands[at] ?? 0, level * 0.72)); // up at once and down slowly, as the ear does
      const isStill = levels.every((level) => level < 0.05);
      paint(context, middle.current!.offsetWidth, isStill ? undefined : levels, waits ? (1 - Math.cos((Date.now() / BREATH) * 2 * Math.PI)) / 2 : 0, isAgent || waits);
      timer = setTimeout(() => (frame = requestAnimationFrame(draw)), isStill && waits === false ? SLOW : FAST);
    };
    draw();
    return () => {
      clearTimeout(timer);
      cancelAnimationFrame(frame);
    };
  }, [sound, waits]);
  return (
    <span className="relative flex h-6 w-full items-center justify-center">
      <canvas ref={canvas} aria-hidden className={cn('absolute inset-0 size-full text-foreground motion-reduce:hidden', isDimmed && 'opacity-50')} />
      <span ref={middle} className="relative">{children}</span>
    </span>
  );
}

function paint(context: CanvasRenderingContext2D, gap: number, levels: number[] | undefined, breath: number, isAccent: boolean) {
  const { canvas } = context;
  const [width, scale] = [canvas.clientWidth, devicePixelRatio];
  if (canvas.width !== Math.round(width * scale)) [canvas.width, canvas.height] = [Math.round(width * scale), HEIGHT * scale];
  context.setTransform(scale, 0, 0, scale, 0, 0);
  context.clearRect(0, 0, width, HEIGHT);
  const style = getComputedStyle(canvas);
  context.fillStyle = isAccent ? style.getPropertyValue('--primary') : style.color;
  const count = Math.max(0, Math.floor(((width - gap) / 2 - AIR + STEP - THICK) / STEP));
  const loudest = Math.max(...(levels ?? [0]));
  for (let at = 0; at < count; at++) {
    const far = at / Math.max(count - 1, 1);
    const rest = 0.35 * (1 - 0.5 * far);
    let tall = 0.4 * breath * (1 - far);
    if (levels) {
      const place = far * (levels.length - 1);
      const low = Math.floor(place);
      const band = levels[low]! * (1 - place + low) + (levels[low + 1] ?? 0) * (place - low);
      tall = (0.35 * loudest + 0.65 * band) ** 1.4 * (1 - 0.35 * far); // part of the whole voice in every bar, so it opens as one
    }
    const height = THICK + tall * (HEIGHT - THICK);
    context.globalAlpha = levels ? rest + (1 - 0.35 * far - rest) * Math.min(1, (height - THICK) / 6) : rest;
    const from = gap / 2 + AIR + at * STEP;
    context.beginPath();
    context.roundRect(width / 2 + from, (HEIGHT - height) / 2, THICK, height, THICK / 2);
    context.roundRect(width / 2 - from - THICK, (HEIGHT - height) / 2, THICK, height, THICK / 2);
    context.fill();
  }
}
