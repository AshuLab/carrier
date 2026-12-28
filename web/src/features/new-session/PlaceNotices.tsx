import { Notice, Problem } from '@/components/Notice';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { CatalogState } from '../../../../src/client/host/catalog.ts';
import type { NewSessionStore } from '../../core/new-session/new-session.ts';
import { startOf, type NewSessionState } from '../../core/new-session/state.ts';
import { branchChange, offersWorktree } from '../../core/projects/workspace.ts';
import { startWarningWords } from './branch-words.ts';

const locale = navigator.language;

/** What stands in the way of the new session, and what the person should know before sending. */
export function PlaceNotices({ store, state, has }: { store: NewSessionStore; state: NewSessionState; has: CatalogState }) {
  const { info, worktree, picked, placeProblem } = state;
  const start = startOf(state, has);
  const dirty = worktree ? 0 : (info?.dirty ?? 0);
  const notes = [state.branchesPartial && copy.newSessionBranchesPartial(locale), start && info && startWarningWords(info, start)].filter((note) => typeof note === 'string');
  const agents = has.offers?.agents ?? [];
  const problems = [has.offersRefused, state.fetchProblem, state.optionsProblem, state.problem].filter((one) => one !== undefined);
  return (
    <>
      {placeProblem && <Problem title={copy.newSessionFolderFailed(locale)} action={<Button variant="outline" size="xs" onClick={() => void store.retryPlace()}>{copy.epicsTryAgain(locale)}</Button>}>{placeProblem.message}</Problem>}
      {worktree && state.nameReason && <Problem title={copy.newSessionNameCannotBeUsed(locale)}>{state.nameReason}</Problem>}
      {problems.map(({ message }) => <Problem key={message}>{message}</Problem>)}
      {agents.length > 0 && agents.every(({ found }) => found === false) && <Problem>{copy.newSessionNoProvider(locale, { reasons: agents.map(({ name }) => copy.newSessionAgentIs(locale, { name, note: copy.newSessionAgentMissing(locale) })).join(', ') })}</Problem>}
      {dirty > 0 && (
        <Notice action={offersWorktree(info) && <Button variant="outline" size="xs" onClick={() => void store.useWorktree(true)}>{copy.newSessionUseWorktree(locale)}</Button>}>
          {(branchChange(info, picked) === undefined ? copy.newSessionUncommittedWarning : copy.newSessionBranchChangeWarning)(locale, { count: dirty })}
        </Notice>
      )}
      {notes.map((note) => <Notice key={note}>{note}</Notice>)}
    </>
  );
}
