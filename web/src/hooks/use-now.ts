import { useEffect, useState } from 'react';

/** The time, moving once a second while `ticks`. */
export function useNow(ticks = true): number {
  const [now, setNow] = useState(Date.now);
  useEffect(() => {
    if (ticks === false) return;
    setNow(Date.now());
    const every = setInterval(() => setNow(Date.now()), 1000);
    return () => clearInterval(every);
  }, [ticks]);
  return now;
}
