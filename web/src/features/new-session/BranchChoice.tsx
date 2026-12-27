import { DicesIcon, RefreshCwIcon } from '@/components/icons';
import { useSyncExternalStore } from 'react';
import { Button } from '@/components/ui/button';
import { Combobox, ComboboxContent, ComboboxEmpty, ComboboxInput, ComboboxItem, ComboboxList } from '@/components/ui/combobox';
import { InputGroup, InputGroupAddon, InputGroupButton, InputGroupInput, InputGroupText } from '@/components/ui/input-group';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../core/copy/copy.generated.ts';
import type { CatalogState } from '../../core/host/catalog.ts';
import type { NewSessionStore } from '../../core/new-session/new-session.ts';
import { startOf, toClone } from '../../core/new-session/state.ts';
import { offersWorktree, startWarning, type Side } from '../../core/projects/workspace.ts';

const locale = navigator.language;
const wheres = { folder: copy.newSessionCurrentFolder(locale), worktree: copy.newSessionNewWorktree(locale) };
const sides: Record<Side, string> = { remote: 'origin', local: 'local' };

/** Whether it works in the folder itself or in a worktree, and on what branch. */
export function BranchChoice({ store, has }: { store: NewSessionStore; has: CatalogState }) {
  const state = useSyncExternalStore(store.subscribe, store.state);
  const { info, worktree, picked, fetching } = state;
  if (info === undefined || info.git === false) return null;
  const start = startOf(state, has);
  const warning = start && startWarning(info, start);
  const notes = [
    state.unreachable && copy.newSessionUnreachable(locale),
    info.dirty > 0 && worktree === false && copy.newSessionUncommittedWarning(locale, { count: info.dirty }),
    warning && (warning.kind === 'behind' ? copy.newSessionBehindOrigin(locale, { count: warning.count }) : copy.newSessionNotPushed(locale, { count: warning.count })),
    state.branchesPartial && copy.newSessionBranchesPartial(locale),
  ].filter((note) => note);
  return (
    <>
      <Select items={wheres} value={worktree ? 'worktree' : 'folder'} onValueChange={(next) => void store.useWorktree(next === 'worktree')}>
        <SelectTrigger aria-label={copy.newSessionWhereItWorks(locale)}><SelectValue /></SelectTrigger>
        <SelectContent>
          <SelectItem value="folder">{wheres.folder}</SelectItem>
          <SelectItem value="worktree" disabled={offersWorktree(info) === false}>{wheres.worktree}</SelectItem>
        </SelectContent>
      </Select>
      {info.branches.length > 0 && (
        <div className="flex items-center gap-1">
          <Combobox items={info.branches.map(({ name }) => name)} value={picked ?? info.branch ?? null} onValueChange={(next) => next && store.chooseBranch(next)}>
            <ComboboxInput className="w-56" aria-label={worktree ? copy.newSessionStartBranch(locale) : copy.newSessionBranchOfFolder(locale)} placeholder={copy.newSessionChooseBranch(locale)} />
            <ComboboxContent>
              <ComboboxEmpty>{copy.newSessionNoBranches(locale)}</ComboboxEmpty>
              <ComboboxList>{(name: string) => <ComboboxItem key={name} value={name}>{name}</ComboboxItem>}</ComboboxList>
            </ComboboxContent>
          </Combobox>
          {toClone(state) !== true && <Button variant="ghost" size="icon" aria-label={copy.newSessionFetchNow(locale)} title={copy.newSessionFetchHelp(locale)} disabled={fetching} onClick={() => void store.fetchNow()}>{fetching ? <Spinner /> : <RefreshCwIcon />}</Button>}
        </div>
      )}
      {start?.side && (
        <Select items={sides} value={start.side} onValueChange={(next) => next && store.chooseBranch(start.branch, next)}>
          <SelectTrigger aria-label={copy.newSessionStartFrom(locale)}><SelectValue /></SelectTrigger>
          <SelectContent>{Object.entries(sides).map(([side, words]) => <SelectItem key={side} value={side}>{words}</SelectItem>)}</SelectContent>
        </Select>
      )}
      {worktree && (
        <InputGroup className="w-64">
          <InputGroupAddon><InputGroupText>carrier/</InputGroupText></InputGroupAddon>
          <InputGroupInput aria-label={copy.newSessionWorktreeName(locale)} placeholder={copy.newSessionNamePlaceholder(locale)} aria-invalid={state.nameState === 'problem'} value={state.name} onChange={({ target }) => store.setName(target.value)} />
          <InputGroupAddon align="inline-end"><InputGroupButton size="icon-xs" aria-label={copy.newSessionSuggestAnother(locale)} title={copy.newSessionSuggestAnother(locale)} onClick={() => void store.rollName()}>{state.nameState === 'suggesting' ? <Spinner /> : <DicesIcon />}</InputGroupButton></InputGroupAddon>
        </InputGroup>
      )}
      {worktree && state.nameReason && <p role="alert" className="w-full text-sm text-destructive">{state.nameReason}</p>}
      {notes.length > 0 && <p className="w-full text-sm text-muted-foreground">{notes.join(' · ')}</p>}
    </>
  );
}
