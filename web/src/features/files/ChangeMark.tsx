import { cn } from 'cn';
import * as copy from '../../../../src/client/copy/copy.generated.ts';

const locale = navigator.language;
const changes: Record<string, { words: string; color: string }> = {
  A: { words: copy.explorerRowAdded(locale), color: 'text-green-600 dark:text-green-400' }, D: { words: copy.explorerRowDeleted(locale), color: 'text-destructive' },
  '?': { words: copy.explorerRowUntracked(locale), color: 'text-green-600 dark:text-green-400' },
};
const modified = { words: copy.explorerRowModified(locale), color: 'text-amber-600 dark:text-amber-400' };
const looks = (change: string) => changes[change] ?? modified;
export const changeColor = (change: string | undefined) => change && looks(change).color;

/** The letter that says how a file changed. */
export const ChangeMark = ({ change }: { change: string }) => <span className={cn('ml-auto text-xs', looks(change).color)} title={looks(change).words} aria-label={looks(change).words}>{change}</span>;
