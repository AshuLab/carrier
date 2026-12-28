import type { useBackground } from './useBackground.ts';

/** The picture behind the whole window, softened and under a veil of the window's color. */
export const BackgroundPicture = ({ shown, look: { window, blur, veil, saturation } }: Pick<ReturnType<typeof useBackground>, 'shown' | 'look'>) => (
  <div aria-hidden className="pointer-events-none fixed inset-0 -z-10 overflow-hidden">
    {/* past the edges, which the blur would fade */}
    <img src={shown?.source} alt="" className="absolute max-w-none object-cover" style={{ inset: -2 * blur, width: `calc(100% + ${4 * blur}px)`, height: `calc(100% + ${4 * blur}px)`, filter: `saturate(${saturation}) blur(${blur}px)` }} />
    <div className="absolute inset-0" style={{ backgroundColor: window, opacity: veil }} />
  </div>
);
