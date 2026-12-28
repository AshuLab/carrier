import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { CheckedRef, ProjectRef } from '../../../core/projects/project-refs.ts';
import { sizeWords } from './project-words.ts';

const locale = navigator.language;

/** Whose it is: a session, or the kind of worktree. Nothing of a branch with no session. */
export function refOwner({ where, session, category, branch }: ProjectRef): string | undefined {
  if (where === 'main') return copy.projectsWorktreeMainClone(locale);
  if (session !== null) return session.title ?? copy.projectsWorktreeUntitled(locale);
  if (where !== 'worktree') return undefined;
  if (category === 'sessions') return copy.projectsWorktreeNoSession(locale);
  return category === 'epics' ? (branch === null ? copy.projectsWorktreeKindReviewer(locale) : copy.projectsWorktreeKindEpic(locale)) : copy.projectsWorktreeKindOwn(locale);
}

/** Where its work stands. Before it is checked, only what the list knows. */
export function refFacts(ref: ProjectRef, checked: CheckedRef | undefined): string[] {
  const { where, isDefault, origin, open, locked } = ref;
  const listed = [
    isDefault && where !== 'main' && copy.projectsRefsDefaultBranch(locale),
    where === 'origin' && copy.projectsRefsOnlyOrigin(locale),
    where === 'branch' && origin !== null && !isDefault && copy.projectsRefsBothPlaces(locale),
    open && copy.projectsWorktreeStateOpen(locale),
    locked && copy.projectsRefsRunning(locale),
  ];
  const known = checked === undefined ? [] : checked.unread ? [copy.projectsRefsUnreadable(locale)] : [
    checked.dirty > 0 && copy.projectsRefsDirty(locale, { count: checked.dirty }),
    checked.onlyHere > 0 && checked.pullRequest?.state !== 'merged' && copy.projectsRefsOnlyHere(locale, { count: checked.onlyHere }),
    pullRequestWords(checked) ?? (checked.verdict === 'safe' ? !isDefault && copy.projectsWorktreeStateInMain(locale) : checked.verdict === 'pushed' && copy.projectsWorktreeStatePushed(locale)),
  ];
  return [...listed, ...known].filter((words): words is string => typeof words === 'string');
}
const pullRequestWords = ({ pullRequest }: CheckedRef) => pullRequest && { merged: copy.projectsWorktreeStateMerged(locale), open: copy.projectsWorktreeStatePrOpen(locale), draft: copy.projectsWorktreeStatePrOpen(locale), closed: copy.projectsWorktreeStatePrClosed(locale) }[pullRequest.state];

/** "2 worktrees · 1 branch", or that there is nothing. */
export const holdsWords = (worktrees: number, branches: number) =>
  [worktrees > 0 && copy.projectsRefsWorktreeCount(locale, { count: worktrees }), branches > 0 && copy.projectsRefsBranchCount(locale, { count: branches })].filter(Boolean).join(' · ') || copy.projectsRefsNothing(locale);

/** What a clean up takes: "1 worktree (4.9 GB) and 19 branches". */
export function finishedWords(refs: CheckedRef[], size: number): string {
  const trees = refs.filter(({ where }) => where === 'worktree').length;
  const [counted, branches] = [copy.projectsRefsWorktreeCount(locale, { count: trees }), copy.projectsRefsBranchCount(locale, { count: refs.length - trees })];
  const worktrees = size > 0 ? copy.projectsRefsWithSize(locale, { words: counted, size: sizeWords(size) }) : counted;
  return trees === 0 ? branches : trees === refs.length ? worktrees : copy.projectsRefsFinishedBoth(locale, { worktrees, branches });
}

export function reportWords({ done, failed, freed }: { done: number; failed: number; freed: number }): string {
  const removed = copy.projectsRefsReport(locale, { count: done });
  const report = freed > 0 ? copy.projectsRefsReportFreed(locale, { report: removed, size: sizeWords(freed) }) : removed;
  return failed > 0 ? copy.projectsRefsReportFailed(locale, { report, count: failed }) : report;
}

/** Why it cannot be picked with others. */
export function pickRefusal({ locked, open, isDefault, where }: ProjectRef): string | undefined {
  if (locked) return copy.projectsRefsEpicRunning(locale);
  if (open) return copy.projectsRefsOpenAlone(locale);
  if (isDefault) return copy.projectsRefsDefaultAlone(locale);
  return where === 'origin' ? copy.projectsRefsOriginAlone(locale) : undefined;
}
