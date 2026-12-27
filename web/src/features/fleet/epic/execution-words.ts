import * as copy from '../../../core/copy/copy.generated.ts';
import type { Counts } from '../../../core/fleet/epics/output.ts';
import type { EpicSession } from '../../../core/fleet/epics/sessions.ts';
import { agentName } from '../home-words.ts';

const locale = navigator.language;
type Session = EpicSession['session'];

export const roleOf = ({ stage }: Session): string =>
  ({ triage: 'Triage', refine: 'Refine', ship: copy.sessionRoleShip(locale), review: copy.sessionRoleReview(locale), fix: copy.sessionRoleFix(locale), lead: copy.fleetSetupLeadTitle(locale) })[stage];
export const placeOf = ({ stage, round }: Session): string | undefined =>
  round !== null ? copy.sessionPlaceRound(locale, { round: String(round) }) : stage === 'ship' ? copy.sessionPlaceShip(locale) : stage === 'review' ? copy.sessionPlaceReview(locale) : stage === 'fix' ? copy.sessionPlaceFix(locale) : undefined;
/** The tool it ran on, its account, its model and how hard it thought. */
export const howOf = ({ session: { agent }, effort, bot }: EpicSession) => [bot && agentName(agent.harness), agent.provider, agent.model, effort].filter(Boolean).join(' · ');

export function countWords({ calls, edits, tests, errors }: Counts): string[] {
  const all: [number, (locale: string, args: { count: number }) => string][] = [[calls, copy.epicsSliceCalls], [edits, copy.epicsSliceEdits], [tests, copy.epicsSliceTests], [errors, copy.epicsSliceErrors]];
  return all.flatMap(([count, words]) => (count > 0 ? [words(locale, { count })] : []));
}

export const outcomes = { completed: copy.sessionOutcomeCompleted(locale), changes_requested: copy.sessionOutcomeChangesRequested(locale), needs_human: copy.sessionOutcomeNeedsHuman(locale) };
export const ciWords = { passed: copy.sessionCiPassed(locale), absent: copy.sessionCiAbsent(locale) };

/** How many of an epic's agents are always in view; the ones before are folded into one card. */
export const SHOWN = 5;
/** The roles of the ones folded, each once, and the time they took together. */
export function earlierWords(sessions: EpicSession[], span: (ms: number) => string): string {
  const ms = sessions.reduce((sum, { session: { startedAt, finishedAt } }) => sum + (finishedAt === null ? 0 : finishedAt - startedAt), 0);
  return [[...new Set(sessions.map(({ session }) => roleOf(session)))].join(', '), ms > 0 && span(ms)].filter(Boolean).join(' · ');
}
