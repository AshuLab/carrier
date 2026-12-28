import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { losesWork, removalOf, removalsOf, type CheckedRef, type Removal } from './project-refs.ts';

// What is asked before a branch or a worktree goes: what is lost, what stays, and one answer for each way to do it (the Mac app's `ProjectRefQuestions.swift`).

type Answer = { title: string; removals: Removal[] };
/** The first answer takes the least. */
export type RefQuestion = { title: string; message: string; answers: [Answer, Answer?] };
export const refTitle = ({ branch }: Pick<CheckedRef, 'branch'>, locale: string) => branch ?? copy.projectsWorktreeDetached(locale);

/** One of them, from what its check found. */
export function refQuestion(ref: CheckedRef, defaultBranch: string, locale: string): RefQuestion {
  const { where, branch, origin, isDefault, open, session, sessionBranch, dirty, hidden, onlyHere, env, verdict, pullRequest } = ref;
  const name = refTitle(ref, locale);
  const commits = onlyHere > 0 && copy.projectsRefsSaysCommits(locale, { count: onlyHere });
  const asked = (title: string, says: (string | false)[], ...answers: RefQuestion['answers']): RefQuestion => ({ title, message: says.filter(Boolean).join('\n'), answers });
  if (where === 'main') return asked(copy.projectsRefsAskDelete(locale, { name }), [copy.projectsRefsSaysMain(locale, { branch: defaultBranch }), commits], { title: copy.projectsRefsAnswerSwitch(locale, { branch: defaultBranch }), removals: [removalOf(ref)] });
  if (where === 'origin') return asked(copy.projectsRefsAskDeleteOrigin(locale, { name }), [copy.projectsRefsSaysForEveryone(locale), commits], { title: copy.projectsRefsAnswerDeleteOrigin(locale), removals: [removalOf(ref)] });
  if (where === 'worktree') {
    const isLost = losesWork(ref);
    const both = open ? copy.projectsRefsAnswerStopBoth(locale) : isLost || onlyHere > 0 ? copy.projectsRefsAnswerRemoveBothAnyway(locale) : copy.projectsRefsAnswerRemoveBoth(locale);
    return asked(
      copy.projectsRefsAskRemove(locale, { name }),
      [
        open && copy.projectsRefsSaysStops(locale),
        dirty > 0 && copy.projectsRefsSaysLostFiles(locale, { count: dirty }),
        hidden && copy.projectsRefsSaysHidden(locale),
        env.length === 0 ? copy.projectsRefsSaysIgnored(locale) : copy.projectsRefsSaysEnv(locale, { files: env.join(', ') }),
        session !== null && copy.projectsRefsSaysSessionStays(locale),
        session !== null && sessionBranch && copy.projectsRefsSaysSessionIfBranch(locale),
        onlyHere > 0 && (branch === null ? commits : copy.projectsRefsSaysCommitsIfBranch(locale, { count: onlyHere })),
      ],
      { title: open ? copy.projectsRefsAnswerStop(locale) : isLost ? copy.projectsRefsAnswerRemoveAnyway(locale) : copy.projectsRefsAnswerRemove(locale), removals: [removalOf(ref)] },
      branch === null || isDefault ? undefined : { title: both, removals: [removalOf(ref, { branch: true })] },
    );
  }
  if (isDefault) return asked(copy.projectsRefsAskDeleteLocal(locale, { name }), [copy.projectsRefsSaysDefault(locale, { name })], { title: copy.projectsRefsAnswerDeleteLocal(locale), removals: [removalOf(ref)] });
  const isLost = verdict !== 'safe' && onlyHere > 0;
  const isInReview = pullRequest?.state === 'open' || pullRequest?.state === 'draft';
  const says = [
    verdict === 'safe' && copy.projectsRefsSaysMerged(locale, { branch: defaultBranch }),
    origin !== null && (isInReview ? copy.projectsRefsSaysClosesPr(locale, { number: String(pullRequest!.number) }) : copy.projectsRefsSaysOnOrigin(locale)),
    isLost && commits,
    sessionBranch && copy.projectsRefsSaysSessionGone(locale),
  ];
  const title = copy.projectsRefsAskDelete(locale, { name });
  if (origin === null) return asked(title, says, { title: isLost ? copy.projectsRefsAnswerDeleteAnyway(locale) : copy.projectsRefsAnswerDelete(locale), removals: [removalOf(ref)] });
  return asked(title, says, { title: copy.projectsRefsAnswerDeleteLocal(locale), removals: [removalOf(ref)] }, { title: copy.projectsRefsAnswerDeleteBoth(locale), removals: [removalOf(ref, { origin: true })] });
}

/** Several that were picked: a worktree keeps its branch and nothing on GitHub goes. `size` is what their folders take, in words. Undefined when none of them can go. */
export function refsQuestion(picked: CheckedRef[], size: string, defaultBranch: string, locale: string): RefQuestion | undefined {
  const refs = picked.filter(({ unread, open, locked }) => !unread && !open && !locked);
  if (refs.length === 0) return undefined;
  const lost = refs.filter(losesWork);
  const sound = refs.filter((ref) => losesWork(ref) === false);
  const safe = sound.filter(({ verdict }) => verdict === 'safe').length;
  const elsewhere = sound.filter(({ where, origin, verdict }) => where === 'branch' && origin !== null && verdict !== 'safe').length;
  const trees = refs.filter(({ where }) => where === 'worktree');
  const env = [...new Set(trees.flatMap((tree) => tree.env))].sort();
  const count = refs.length;
  const says = [
    safe > 0 && copy.projectsRefsBatchSafe(locale, { count: safe, branch: defaultBranch }),
    elsewhere > 0 && copy.projectsRefsBatchOrigin(locale, { count: elsewhere }),
    lost.length > 0 && copy.projectsRefsBatchLost(locale, { count: lost.length }),
    trees.length > 0 && copy.projectsRefsBatchFolders(locale, { folders: copy.projectsRefsFolderCount(locale, { count: trees.length }), size }),
    env.length > 0 && copy.projectsRefsBatchEnv(locale, { files: env.slice(0, 10).join(', ') }),
    copy.projectsRefsBatchNothingOrigin(locale),
  ];
  const all = { title: lost.length === 0 ? copy.projectsRefsBatchAll(locale, { count }) : copy.projectsRefsBatchLosing(locale, { count }), removals: removalsOf(refs) };
  return {
    title: copy.projectsRefsBatchTitle(locale, { count }), message: says.filter(Boolean).join('\n'),
    answers: lost.length === 0 || sound.length === 0 ? [all] : [{ title: copy.projectsRefsBatchSound(locale, { count: sound.length }), removals: removalsOf(sound) }, all],
  };
}
