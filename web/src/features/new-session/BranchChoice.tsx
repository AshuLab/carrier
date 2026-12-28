import { useSyncExternalStore } from 'react';
import { DicesIcon } from '@/components/icons';
import { InputGroup, InputGroupAddon, InputGroupButton, InputGroupInput, InputGroupText } from '@/components/ui/input-group';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../core/copy/copy.generated.ts';
import type { CatalogState } from '../../core/host/catalog.ts';
import type { NewSessionStore } from '../../core/new-session/new-session.ts';
import { startOf } from '../../core/new-session/state.ts';
import { offersWorktree } from '../../core/projects/workspace.ts';
import { BranchDialog } from './BranchDialog.tsx';

const locale = navigator.language;
const wheres = { folder: copy.newSessionCurrentFolder(locale), worktree: copy.newSessionNewWorktree(locale) };

/** Whether it works in the folder itself or in a worktree, and on what branch. */
export function BranchChoice({ store, has }: { store: NewSessionStore; has: CatalogState }) {
  const state = useSyncExternalStore(store.subscribe, store.state);
  const { info, worktree, place, placeProblem, fetching } = state;
  if (info === undefined) return (place?.kind === 'folder' || place?.kind === 'repo') && placeProblem === undefined ? <Spinner aria-label={copy.newSessionReadingBranches(locale)} /> : null;
  if (info.git === false || info.bare) return null;
  const details = { folder: copy.newSessionWhereFolderDetail(locale, { branch: info.branch ?? copy.newSessionDetachedHead(locale) }), worktree: copy.newSessionWhereWorktreeDetail(locale) };
  return (
    <>
      {copy.newSessionOn(locale)}
      <Select items={wheres} value={worktree ? 'worktree' : 'folder'} onValueChange={(next) => void store.useWorktree(next === 'worktree')}>
        <SelectTrigger size="sm" className="border-0 bg-secondary font-medium text-secondary-foreground dark:bg-secondary" aria-label={copy.newSessionWhereItWorks(locale)}><SelectValue /></SelectTrigger>
        <SelectContent className="w-80">
          {(['folder', 'worktree'] as const).map((where) => (
            <SelectItem key={where} value={where} disabled={where === 'worktree' && offersWorktree(info) === false}>
              <span className="flex flex-col gap-0.5 whitespace-normal">{wheres[where]}<span className="text-xs text-muted-foreground">{details[where]}</span></span>
            </SelectItem>
          ))}
        </SelectContent>
      </Select>
      {worktree && (
        <InputGroup className="h-7 w-64">
          <InputGroupAddon><InputGroupText>carrier/</InputGroupText></InputGroupAddon>
          <InputGroupInput aria-label={copy.newSessionWorktreeName(locale)} placeholder={copy.newSessionNamePlaceholder(locale)} aria-invalid={state.nameState === 'problem'} value={state.name} onChange={({ target }) => store.setName(target.value)} />
          <InputGroupAddon align="inline-end"><InputGroupButton size="icon-xs" aria-label={copy.newSessionSuggestAnother(locale)} title={copy.newSessionSuggestAnother(locale)} onClick={() => void store.rollName()}>{state.nameState === 'suggesting' ? <Spinner /> : <DicesIcon />}</InputGroupButton></InputGroupAddon>
        </InputGroup>
      )}
      {info.branches.length > 0 && <span className="flex min-w-0 items-center gap-2">{worktree && copy.newSessionFrom(locale)}<BranchDialog store={store} state={state} start={startOf(state, has)} /></span>}
      {fetching && <Spinner aria-label={copy.newSessionFetchingBranches(locale)} />}
    </>
  );
}
