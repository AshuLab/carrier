import { encode } from 'uqr';
import { useMemo } from 'react';

/** Always dark on white, which is what a camera reads. */
export function QrCode({ text, label }: { text: string; label: string }) {
  const { size, path } = useMemo(() => {
    const { data } = encode(text, { border: 2 });
    return { size: data.length, path: data.flatMap((row, y) => row.flatMap((isDark, x) => (isDark ? `M${x} ${y}h1v1h-1z` : []))).join('') };
  }, [text]);
  return <svg role="img" aria-label={label} viewBox={`0 0 ${size} ${size}`} shapeRendering="crispEdges" className="size-56 rounded-lg bg-white"><path d={path} fill="#000" /></svg>;
}
