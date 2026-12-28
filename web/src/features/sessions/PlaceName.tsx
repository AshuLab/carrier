import { FolderIcon, GitBranchIcon } from '@/components/icons';
import type { SessionRow } from '../../core/sessions/rows.ts';
import { placeWords } from './session-words.ts';

/** Where a session works: a branch, in the letters of code, or a folder. */
export function PlaceName({ row }: { row: SessionRow }) {
  const isBranch = row.session.workspace.kind === 'worktree' && row.session.scratch === false;
  const Place = isBranch ? GitBranchIcon : FolderIcon;
  return <span className="flex min-w-0 items-center gap-1"><Place className="size-3 shrink-0" /><span className={isBranch ? 'truncate font-mono text-[0.6875rem]' : 'truncate'}>{placeWords(row)}</span></span>;
}
