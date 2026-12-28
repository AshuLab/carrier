import { useEffect, useRef, useState } from 'react';

/** Whether what is in an element cut to a height does not fit in it, asked while `isCut`; it keeps the last answer when it opens. */
export function useOverflow<Kind extends HTMLElement>(isCut: boolean) {
  const cut = useRef<Kind>(null);
  const [overflows, setOverflows] = useState(false);
  useEffect(() => {
    if (isCut === false) return;
    const { current } = cut;
    const look = new ResizeObserver(() => setOverflows(current!.scrollHeight > current!.clientHeight + 1));
    for (const one of [current!, ...current!.children]) look.observe(one);
    return () => look.disconnect();
  }, [isCut]);
  return { cut, overflows };
}
