import type { ReactElement, ReactNode } from 'react';
import { Facts, type Fact } from '@/components/Facts';
import { PeekCard } from '@/components/PeekCard';
import * as copy from '../../core/copy/copy.generated.ts';
import { pipeline } from '../../core/fleet/epics/pipeline.ts';
import type { EpicRow } from '../../core/fleet/epics/rows.ts';
import type { Preferences } from '../../core/preferences/preferences.generated.ts';
import { timeAgoWords } from '../../core/preferences/time.ts';
import { spanWords } from '../span-words.ts';
import { epicTitle } from './epic-words.ts';
import { PipelineStrip } from './epic/PipelineStrip.tsx';
import { pullRequestOf } from './epic/detail-rows.ts';

const locale = navigator.language;
type Props = { row: EpicRow; chosen: Preferences; now: number };

/** What an epic is for a person who stopped to look: its whole title, how far along it is and since when. */
export const EpicPeek = ({ trigger, children, ...props }: Props & { trigger: ReactElement; children: ReactNode }) => <PeekCard trigger={trigger} card={<Card {...props} />}>{children}</PeekCard>;

function Card({ row, chosen, now }: Props) {
  const active = row.state === 'running' || row.state === 'needsYou' ? row.epic : undefined;
  const pr = pullRequestOf(row);
  const facts: (Fact | false | undefined)[] = [
    active && { label: copy.epicsCardInThisStep(locale), value: spanWords(now - active.stageSince) },
    active !== undefined && active.round !== null && { label: copy.epicsCardReview(locale), value: copy.epicsRoundLine(locale, { round: active.round, max: active.maxReviews }) },
    active?.slices != null && active.slices.total > 0 && { label: copy.epicsDetailsLabelSlices(locale), value: copy.epicsCardClosed(locale, active.slices) },
    row.state === 'cancelled' && Boolean(row.epic.cancelReason) && { label: copy.epicsCardReason(locale), value: row.epic.cancelReason },
    pr !== undefined && { label: copy.epicsCardPr(locale), value: `#${pr}` },
    Boolean(active?.branch) && { label: copy.epicsDetailsLabelBranch(locale), value: <span className="font-mono">{active!.branch}</span> },
  ];
  const known = facts.filter((fact): fact is Fact => Boolean(fact));
  const times = [
    { when: 'queued' as const, at: active?.queuedAt ?? (row.state === 'waiting' ? row.since : undefined) }, { when: 'started' as const, at: active?.startedAt },
    { when: 'finished' as const, at: active || row.state === 'waiting' ? undefined : row.since },
  ].flatMap(({ when, at }) => (at == null ? [] : [copy.epicsCardTime(locale, { when, ago: timeAgoWords(at, now, chosen, locale) })]));
  return (
    <>
      <div><p className="font-medium wrap-anywhere">{epicTitle(row)}</p><p className="text-xs text-muted-foreground">{row.repo} · #{row.issue}</p></div>
      {row.state !== 'waiting' && <div className="overflow-x-auto"><PipelineStrip steps={pipeline(row).slice(1)} isWorking={row.state === 'running'} /></div>}
      {known.length > 0 && <Facts facts={known} />}
      {times.length > 0 && <p className="text-xs text-muted-foreground">{times.join(' · ')}</p>}
    </>
  );
}
