import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { Snapshot } from '../../core/fleet/epics/rows.ts';
import type { Shown } from '../../core/fleet/kept.ts';
import type { FleetWork } from '../../core/fleet/standing.ts';
import { spanWords } from '../span-words.ts';
import { workWords } from './epic-words.ts';

// Fleet's block of controls, the same in every state. The same as `apple/Sources/CarrierCore/Fleet/FleetControl.swift`.

const locale = navigator.language;
export type FleetButton = 'checkNow' | 'pause' | 'resume' | 'stop' | 'start' | 'retry' | 'settings' | 'stopNow' | 'keepRunning';
export type Control = { is: FleetWork['is'] | 'starting' | 'failed'; title: string; line: string; buttons: FleetButton[] };
export type Known = {
  work: FleetWork['is'];
  shown?: Shown;
  isStarting: boolean;
  /** Why the last start did not come up. */
  failure?: string;
  isReady: boolean;
  /** What keeps it from starting. */
  missing?: string;
  isOtherVersion: boolean;
};

const reposOf = ({ repos }: Snapshot) => repos;
const halfwayOf = ({ epics }: Snapshot) => epics.filter(({ status }) => status === 'running').length;

function runningLine({ problem, paused, slots: { busy, total }, nextCheckAt, now }: Snapshot): string {
  if (problem !== null) return problem;
  if (paused) return busy > 0 ? copy.fleetControlPausedBusy(locale, { busy }) : copy.fleetControlPaused(locale);
  const work = busy === 0 ? copy.fleetControlIdle(locale, { total }) : busy < total ? copy.fleetControlWorking(locale, { busy, free: total - busy }) : copy.fleetControlFull(locale, { busy });
  return nextCheckAt !== null && nextCheckAt > now ? `${work} ${copy.fleetControlNextCheck(locale, { duration: spanWords(nextCheckAt - now) })}` : work;
}

export function fleetControl({ work, shown, isStarting, failure, isReady, missing, isOtherVersion }: Known): Control {
  const title = workWords[work];
  if (shown?.isOff === false) {
    const { snapshot } = shown;
    if (snapshot.stopping) return { is: 'stopping', title: copy.fleetControlStopping(locale), line: copy.fleetControlStoppingLine(locale, { count: snapshot.sessions.length }), buttons: ['stopNow', 'keepRunning'] };
    return { is: work, title, line: runningLine(snapshot), buttons: snapshot.paused ? ['stop', 'resume'] : ['checkNow', 'pause', 'stop'] };
  }
  if (isStarting) return { is: 'starting', title: copy.fleetControlStarting(locale), line: copy.fleetControlStartingLine(locale), buttons: [] };
  if (isOtherVersion) return { is: 'problem', title, line: copy.lifecycleVersionsDiffer(locale), buttons: [] };
  if (work !== 'stopped') return { is: 'connecting', title, line: copy.lifecycleLooking(locale), buttons: [] };
  const lacks = missing ?? copy.lifecycleStoppedHint(locale);
  if (failure !== undefined) return { is: 'failed', title: copy.fleetControlFailed(locale), line: isReady ? copy.fleetControlFailedLine(locale, { reason: failure }) : lacks, buttons: isReady ? ['retry'] : ['settings', 'retry'] };
  if (isReady === false) return { is: 'stopped', title, line: lacks, buttons: ['settings', 'start'] };
  const count = shown ? halfwayOf(shown.snapshot) : 0;
  const line = shown === undefined ? copy.lifecycleStoppedHint(locale) : count > 0 ? copy.fleetControlResumes(locale, { count, repos: reposOf(shown.snapshot) }) : copy.fleetControlLooks(locale, { repos: reposOf(shown.snapshot) });
  return { is: 'stopped', title, line, buttons: ['start'] };
}

export type StartStep = { title: string; state: 'done' | 'current' | 'error' | 'waiting'; detail: string };
/** The steps of a start that can be seen. `failure` is what its log ended in. */
export function startSteps(failure: string | undefined, shown: Shown | undefined): StartStep[] {
  const after = copy.fleetStepAfter(locale);
  const why = failure && `${failure.trim().split('\n').at(-1)} · ${copy.fleetStepFix(locale)}`;
  return [
    { title: copy.fleetStepPrograms(locale), state: 'done', detail: copy.fleetStepReady(locale) },
    { title: copy.fleetStepEngine(locale), state: why ? 'error' : 'current', detail: why || copy.fleetStepWaiting(locale) },
    ...(shown && halfwayOf(shown.snapshot) > 0 ? [{ title: copy.fleetStepResume(locale), state: 'waiting' as const, detail: after }] : []),
    { title: copy.fleetStepSearch(locale), state: 'waiting', detail: after },
  ];
}
