import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { Counts } from '../../../core/fleet/epics/output.ts';

const locale = navigator.language;

export function countWords({ calls, edits, tests, errors }: Counts): string[] {
  const all: [number, (locale: string, args: { count: number }) => string][] = [[calls, copy.epicsSliceCalls], [edits, copy.epicsSliceEdits], [tests, copy.epicsSliceTests], [errors, copy.epicsSliceErrors]];
  return all.flatMap(([count, words]) => (count > 0 ? [words(locale, { count })] : []));
}

export const outcomes = { completed: copy.sessionOutcomeCompleted(locale), changes_requested: copy.sessionOutcomeChangesRequested(locale), needs_human: copy.sessionOutcomeNeedsHuman(locale) };
export const ciWords = { passed: copy.sessionCiPassed(locale), absent: copy.sessionCiAbsent(locale) };
