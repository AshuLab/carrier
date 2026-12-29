import type { ListedProject, SessionsReplies } from '../../../../../src/client/connection/protocol.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { NotAProject } from '../../../core/projects/projects.ts';
import type { Preferences } from '../../../../../src/client/preferences/preferences.ts';
import { timeWords } from '../../../core/preferences/time.ts';
import type { CheckedRef } from '../../../core/projects/project-refs.ts';

const locale = navigator.language;
export const projectName = ({ name, path }: Pick<ListedProject, 'name' | 'path'>) => name ?? path.split('/').at(-1) ?? path;

/** The marks a project can have in place of its letters. */
export const markWords = {
  code: copy.choiceProjectMarkCode(locale), terminal: copy.choiceProjectMarkTerminal(locale), cube: copy.choiceProjectMarkCube(locale), book: copy.choiceProjectMarkBook(locale), home: copy.choiceProjectMarkHome(locale), bolt: copy.choiceProjectMarkBolt(locale),
  brain: copy.choiceProjectMarkBrain(locale), star: copy.choiceProjectMarkStar(locale), server: copy.choiceProjectMarkServer(locale), cpu: copy.choiceProjectMarkCpu(locale), harddrive: copy.choiceProjectMarkDrive(locale), cloud: copy.choiceProjectMarkCloud(locale),
  world: copy.choiceProjectMarkWorld(locale), package: copy.choiceProjectMarkPackage(locale), tool: copy.choiceProjectMarkTool(locale), flag: copy.choiceProjectMarkFlag(locale), robot: copy.choiceProjectMarkRobot(locale), sparkles: copy.choiceProjectMarkSparkles(locale),
  gitBranch: copy.choiceProjectMarkBranch(locale), bell: copy.choiceProjectMarkBell(locale), chartBar: copy.choiceProjectMarkChart(locale), shieldCheck: copy.choiceProjectMarkShield(locale), message: copy.choiceProjectMarkMessage(locale), user: copy.choiceProjectMarkUser(locale),
};

export function problemOf(error: Error): string {
  if (error instanceof NotAProject === false) return error.message;
  return error.why === 'worktree' ? copy.projectsFolderIsWorktree(locale) : error.why === 'taken' ? copy.projectsFolderAlreadyProject(locale) : copy.projectsFolderClash(locale, { project: error.other ?? '' });
}

type Blocker = Extract<SessionsReplies['deleteProjectFolder'], { deleted: false }>['blockers'][number];
/** What stops the folder of a project from being deleted: where it is and what would be lost. */
export function blockerWords({ path, reason }: Blocker): string {
  const name = path.split('/').at(-1) ?? path;
  return { uncommitted: copy.projectsDeleteUncommitted(locale, { name }), notPushed: copy.projectsDeleteNotPushed(locale, { name }), sessionOpen: copy.projectsDeleteWorktreeSessionOpen(locale, { branch: name }) }[reason];
}

/** Whether a branch or a worktree can go, in two words; nothing until it was checked. */
export function verdictWords({ verdict }: CheckedRef): string | undefined {
  return {
    inUse: copy.projectsWorktreeVerdictInUse(locale), unsaved: copy.projectsWorktreeVerdictUnsavedWork(locale), inReview: copy.projectsWorktreeVerdictInReview(locale),
    safe: copy.projectsWorktreeVerdictSafeToRemove(locale), prClosed: copy.projectsWorktreeVerdictPrClosed(locale), pushed: copy.projectsWorktreeVerdictPushed(locale), unchecked: undefined,
  }[verdict];
}

/** A size on the disk, in the person's own numbers. */
export function sizeWords(bytes: number): string {
  const units = ['byte', 'kilobyte', 'megabyte', 'gigabyte', 'terabyte'] as const;
  const at = Math.min(bytes === 0 ? 0 : Math.floor(Math.log10(bytes) / 3), units.length - 1);
  return new Intl.NumberFormat(locale, { style: 'unit', unit: units[at], maximumFractionDigits: at > 1 ? 1 : 0 }).format(bytes / 1000 ** at);
}

/** How fresh the figure of the disk is. */
export function diskWords(measuredAt: number | null | undefined, isMeasuring: boolean, chosen: Pick<Preferences, 'display.timeStyle' | 'display.clock'>): string {
  if (isMeasuring) return copy.projectsDiskMeasuring(locale);
  if (measuredAt == null) return copy.projectsDiskNotMeasured(locale);
  const age = timeWords(measuredAt, Date.now(), chosen, locale);
  return age === copy.timeNow(locale) ? copy.projectsDiskMeasuredNow(locale) : copy.projectsDiskMeasuredAgo(locale, { age });
}
