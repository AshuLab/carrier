import type { CSSProperties } from 'react';

type Share = { key: string; value: number; color: string };

/** The parts of one whole, each as wide as its share. What each is goes in words under it, after the `ShareDot` of its color. */
export const ShareBar = ({ shares }: { shares: Share[] }) => (
  <span aria-hidden className="flex h-2 w-full gap-px overflow-hidden rounded-full bg-foreground/12">
    {shares.filter(({ value }) => value > 0).map(({ key, value, color }) => <span key={key} className="min-w-0.5 basis-0 bg-(--share)" style={{ '--share': color, flexGrow: value } as CSSProperties} />)}
  </span>
);
export const ShareDot = ({ color }: { color: string }) => <span aria-hidden className="inline-block size-1.75 shrink-0 rounded-full bg-(--share)" style={{ '--share': color } as CSSProperties} />;
