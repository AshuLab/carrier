const lines = (count: number) => count.toLocaleString(navigator.language, { useGrouping: 'always' });

/** How many lines came and how many went. `isQuiet`: in the color of the words around it. */
export const LineCounts = ({ added, removed, isQuiet = false }: { added: number; removed: number; isQuiet?: boolean }) => <span className="text-xs tabular-nums"><span className={isQuiet ? undefined : 'text-green-600 dark:text-green-400'}>+{lines(added)}</span> <span className={isQuiet ? undefined : 'text-destructive'}>−{lines(removed)}</span></span>;
