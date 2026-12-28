/** How many, or how much of something. */
export const Count = ({ children }: { children: string | number }) => <span className="text-xs font-normal text-muted-foreground tabular-nums">{children}</span>;

/** A title and, beside it, how many it has. */
export const Counted = ({ title, count }: { title: string; count?: string | number }) => <span className="flex items-baseline gap-1.5">{title}{count !== undefined && <Count>{count}</Count>}</span>;
