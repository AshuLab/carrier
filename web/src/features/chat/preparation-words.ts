import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { Preparation, PreparationStep } from '../../core/chat/feed/preparations.ts';

const locale = navigator.language;
type Words = Record<PreparationStep['status'], (locale: string) => string>;
const steps: Record<Exclude<PreparationStep['step'], 'action'>, Words> = {
  clone: { running: copy.epicsStepCloneRunning, done: copy.epicsStepCloneDone, failed: copy.epicsStepCloneFailed },
  fetch: { running: copy.epicsStepFetchRunning, done: copy.epicsStepFetchDone, failed: copy.epicsStepFetchFailed },
  project: { running: copy.epicsStepProjectRunning, done: copy.epicsStepProjectDone, failed: copy.epicsStepProjectFailed },
  worktree: { running: copy.epicsStepWorktreeRunning, done: copy.epicsStepWorktreeDone, failed: copy.epicsStepWorktreeFailed },
  checkout: { running: copy.epicsStepCheckoutRunning, done: copy.epicsStepCheckoutDone, failed: copy.epicsStepCheckoutFailed },
  restore: { running: copy.epicsStepRestoreRunning, done: copy.epicsStepRestoreDone, failed: copy.epicsStepRestoreFailed },
  agent: { running: copy.epicsStepAgentRunning, done: copy.epicsStepAgentDone, failed: copy.epicsStepAgentFailed },
  message: { running: copy.epicsStepMessageRunning, done: copy.epicsStepMessageDone, failed: copy.epicsStepMessageFailed },
};
const named = { running: copy.epicsStepActionRunning, done: copy.epicsStepActionDone, failed: copy.epicsStepActionFailed };
const unnamed: Words = { running: copy.epicsStepAnActionRunning, done: copy.epicsStepAnActionDone, failed: copy.epicsStepAnActionFailed };

export function wordsOfStep({ step, status, action }: PreparationStep): string {
  if (step !== 'action') return steps[step][status](locale);
  return action === undefined ? unnamed[status](locale) : named[status](locale, { name: action });
}
export const titleOfPreparation = ({ steps: all, live }: Preparation) =>
  all.some(({ status }) => status === 'failed') ? copy.epicsPrepFailed(locale) : live ? copy.epicsPrepPreparing(locale) : copy.epicsPrepDone(locale);
