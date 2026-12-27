import { BotIcon, SparklesIcon } from '@/components/icons';
import { FoldCard } from '@/components/FoldCard';
import { EmptyLine } from '@/components/EmptyState';
import { Problem } from '@/components/Notice';
import * as copy from '../../../core/copy/copy.generated.ts';
import type { Lane, OutputRow } from '../../../core/fleet/epics/output.ts';
import type { Preferences } from '../../../core/preferences/preferences.ts';
import { durationWords } from '../../chat/figures.ts';
import { Markdown } from '../../chat/Markdown.tsx';
import { Timer, ToolRun } from '../../chat/ToolRun.tsx';
import { countWords } from './execution-words.ts';

const locale = navigator.language;

/** What an agent said and did, in order, with each subagent where it began. */
export const OutputRows = ({ rows, chosen }: { rows: OutputRow[]; chosen: Preferences }) => (
  <div className="flex min-w-0 flex-col gap-3">
    {rows.map((row) => {
      switch (row.row) {
        case 'say': return <Markdown key={row.id} text={row.text} />;
        case 'note': return <p key={row.id} className="text-xs text-muted-foreground">{row.text}</p>;
        case 'error': return <Problem key={row.id}>{row.text}</Problem>;
        case 'skill': return <FoldCard key={row.id} icon={<SparklesIcon />} status={row.call.status === 'running' ? 'running' : row.call.status === 'failed' ? 'failed' : 'done'} title={row.call.arg || row.call.tool} />;
        case 'tools': return <ToolRun key={row.id} chosen={chosen} openSubagent={() => {}} run={{ id: String(row.id), row: 'tools', calls: row.calls, thoughts: [], subagents: [], erred: false }} />;
        case 'lane': return <LaneCard key={row.id} lane={row.lane} chosen={chosen} />;
      }
    })}
  </div>
);

/** A subagent and the slice it builds; opened, what it did. */
function LaneCard({ lane, chosen }: { lane: Lane; chosen: Preferences }) {
  const { slice, title, status, startedAt, endedAt, resumes, step, counts, rows } = lane;
  const facts = [
    lane.lane !== undefined && copy.epicsSliceLane(locale, { number: lane.lane }), slice && (slice.prNumber === null ? copy.epicsLaneNoPullRequest(locale) : copy.epicsLanePullRequest(locale, { state: slice.prState ?? 'plain', number: String(slice.prNumber) })),
    resumes > 0 && copy.epicsLaneResumed(locale, { count: resumes }), step, status === 'failed' && copy.epicsSliceIncomplete(locale),
  ].filter(Boolean);
  return (
    <FoldCard
      status={status === 'running' ? 'running' : status === 'failed' ? 'failed' : 'done'} icon={slice ? undefined : <BotIcon />}
      title={slice ? `#${slice.number} ${slice.title}` : (title ?? copy.epicsLaneSubagent(locale))}
      time={status === 'running' ? startedAt !== undefined && <Timer since={startedAt} /> : startedAt !== undefined && endedAt !== undefined && durationWords(endedAt - startedAt)}
      footer={<p className="text-xs text-muted-foreground">{[...facts, ...countWords(counts)].join(' · ') || copy.epicsSliceStarting(locale)}</p>}
    >
      {rows.length > 0 ? <OutputRows rows={rows} chosen={chosen} /> : <EmptyLine>{copy.emptyNoActivityTitle(locale)}</EmptyLine>}
    </FoldCard>
  );
}
