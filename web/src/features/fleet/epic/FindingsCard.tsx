import { CheckIcon } from '@/components/icons';
import { FoldCard } from '@/components/FoldCard';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { Findings } from '../../../core/fleet/epics/findings.ts';
import { FindingLine } from './FindingLine.tsx';

const locale = navigator.language;
const marks = { new: copy.epicsMarkNew(locale), carried: copy.epicsMarkCarried(locale), fixed: copy.epicsMarkFixed(locale) };

/** What a review found, or what a fix had to fix. */
export function FindingsCard({ findings: { round, ready, blockers } }: { findings: Findings }) {
  const fixed = blockers.filter(({ mark }) => mark === 'fixed').length;
  const open = blockers.length - fixed;
  const said = [open > 0 && copy.epicsBlockers(locale, { count: open }), fixed > 0 && copy.epicsFindingsFixed(locale, { count: fixed }), round.observations.length > 0 && copy.epicsSuggestions(locale, { count: round.observations.length })].filter(Boolean);
  const isEmpty = blockers.length + round.observations.length === 0;
  return (
    <FoldCard icon={ready ? <CheckIcon /> : undefined} title={ready ? copy.epicsFindingsReady(locale) : copy.epicsFindingsChangesRequested(locale)} summary={said.join(' · ') || copy.epicsFindingsNone(locale)} time={copy.epicsTimelineReview(locale, { number: round.round })} startsOpen={ready === false}>
      {isEmpty === false && (
        <ul className="flex flex-col gap-1">
          {blockers.map(({ id, title, url, mark, approximate }, at) => <FindingLine key={id ?? `b${at}`} title={title} url={url} mark={marks[mark]} isFixed={mark === 'fixed'} isApproximate={approximate} />)}
          {round.observations.map(({ id, title, url }, at) => <FindingLine key={id ?? `o${at}`} title={title} url={url} isMinor />)}
        </ul>
      )}
    </FoldCard>
  );
}
