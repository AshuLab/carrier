const lines = (count: number) => count.toLocaleString(navigator.language, { useGrouping: 'always' });

/** How many lines came and how many went; what did not change is left out. `isQuiet`: in the color of the words around it. */
export const LineCounts = ({ added, removed, isQuiet = false }: { added: number; removed: number; isQuiet?: boolean }) => (
  <span className="flex gap-1 text-xs tabular-nums">
    {added > 0 && <span className={isQuiet ? undefined : 'text-green-600 dark:text-green-400'}>+{lines(added)}</span>}
    {removed > 0 && <span className={isQuiet ? undefined : 'text-destructive'}>−{lines(removed)}</span>}
  </span>
);
