import type { ReactElement, ReactNode } from 'react';
import { Facts, type Fact } from '@/components/Facts';
import { PeekCard } from '@/components/PeekCard';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { pipeline } from '../../core/fleet/epics/pipeline.ts';
import { activeOf, type EpicRow } from '../../core/fleet/epics/rows.ts';
import { spanWords } from '../span-words.ts';
import { epicTitle } from './epic-words.ts';
import { pullRequestOf } from './epic/panel-words.ts';
import { PipelineStrip } from './PipelineStrip.tsx';
import { agoWords, type Times } from './time-words.ts';

const locale = navigator.language;
type Props = { row: EpicRow; times: Times; isOff: boolean };

/** What an epic is for a person who stopped to look: its whole title, how far along it is and since when. */
export const EpicPeek = ({ trigger, children, ...props }: Props & { trigger: ReactElement; children: ReactNode }) => <PeekCard trigger={trigger} card={<Card {...props} />}>{children}</PeekCard>;

function Card({ row, times, isOff }: Props) {
  const active = activeOf(row);
  const isHalted = isOff && (row.state === 'running' || row.state === 'resting');
  const pr = pullRequestOf(row);
  const facts: (Fact | false | undefined)[] = [
    active && isHalted === false && { label: copy.epicsCardInThisStep(locale), value: spanWords(times.now - active.stageSince) },
    active !== undefined && active.round !== null && { label: copy.epicsCardReview(locale), value: copy.epicsRoundLine(locale, { round: active.round, max: active.maxReviews }) },
    active?.slices != null && active.slices.total > 0 && { label: copy.epicsDetailsLabelSlices(locale), value: copy.epicsCardClosed(locale, active.slices) },
    row.state === 'cancelled' && Boolean(row.epic.cancelReason) && { label: copy.epicsCardReason(locale), value: row.epic.cancelReason },
    pr !== undefined && { label: copy.epicsCardPr(locale), value: `#${pr.number}` },
    Boolean(active?.branch) && { label: copy.epicsDetailsLabelBranch(locale), value: <span className="font-mono">{active!.branch}</span> },
  ];
  const known = facts.filter((fact): fact is Fact => Boolean(fact));
  const said = isHalted ? [] : [
    { when: 'queued' as const, at: active?.queuedAt ?? (row.state === 'waiting' ? row.since : undefined) }, { when: 'started' as const, at: active?.startedAt },
    { when: 'finished' as const, at: active || row.state === 'waiting' ? undefined : row.since },
  ].flatMap(({ when, at }) => (at == null ? [] : [copy.epicsCardTime(locale, { when, ago: agoWords(at, times) })]));
  return (
    <>
      <div><p className="font-medium wrap-anywhere">{epicTitle(row)}</p><p className="text-xs text-muted-foreground">{row.repo} · #{row.issue}</p></div>
      {row.state !== 'waiting' && <div className="overflow-x-auto"><PipelineStrip steps={pipeline(row, isHalted)} isWorking={row.state === 'running' && isHalted === false} /></div>}
      {known.length > 0 && <Facts facts={known} />}
      {said.length > 0 && <p className="text-xs text-muted-foreground">{said.join(' · ')}</p>}
    </>
  );
}
