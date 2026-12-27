/** How many lines came and how many went. */
export const LineCounts = ({ added, removed }: { added: number; removed: number }) => <span className="text-xs tabular-nums"><span className="text-green-600 dark:text-green-400">+{added}</span> <span className="text-destructive">−{removed}</span></span>;
