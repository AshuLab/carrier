import type { ReactNode } from 'react';

export type Fact = { label: string; value: ReactNode };

/** What is known of something, each with its name before it. */
export const Facts = ({ facts }: { facts: Fact[] }) => (
  <dl className="grid grid-cols-[auto_1fr] items-baseline gap-x-3 gap-y-1.5 text-xs">
    {facts.map(({ label, value }) => <div key={label} className="contents"><dt className="text-muted-foreground">{label}</dt><dd className="min-w-0 wrap-anywhere">{value}</dd></div>)}
  </dl>
);
