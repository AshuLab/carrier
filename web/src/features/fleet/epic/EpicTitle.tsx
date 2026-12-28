import { Badge } from '@/components/ui/badge';
import { Tile } from '@/components/Tile';
import { WebLink } from '@/components/WebLink';
import * as copy from '../../../core/copy/copy.generated.ts';
import type { EpicRow } from '../../../core/fleet/epics/rows.ts';
import { EpicMark } from '../EpicMark.tsx';
import { epicTitle, needWords, stageLine, stateWords } from '../epic-words.ts';
import { issueUrl, queueLine } from '../home-words.ts';

const locale = navigator.language;
const tones = { needsYou: 'warning', running: 'success', waiting: 'secondary', ready: 'success', done: 'success', cancelled: 'secondary' } as const;

function statusWords(row: EpicRow): string {
  if (row.state === 'running') return copy.epicsStatusRunning(locale, { line: stageLine(row.epic) });
  if (row.state === 'needsYou') return copy.epicsStatusNeedsAttention(locale, { line: needWords(row.epic) });
  if (row.state === 'waiting') return copy.epicsStatusUpNext(locale, { place: queueLine(row.place, undefined) });
  if (row.state === 'cancelled' && row.epic.cancelReason) return copy.epicsStatusCancelledWhy(locale, { reason: row.epic.cancelReason });
  return stateWords[row.state];
}

/** What the epic is and how it stands, with its repository, its issue and the labels that are not Fleet's own. */
export const EpicTitle = ({ row }: { row: EpicRow }) => (
  <div className="flex items-center gap-3.5">
    <Tile><EpicMark row={row} /></Tile>
    <div className="flex min-w-0 flex-col gap-2">
      <h2 className="line-clamp-2 text-xl font-semibold">{epicTitle(row)}</h2>
      <div className="flex flex-wrap items-center gap-2">
        <Badge variant={tones[row.state]} className="h-auto shrink whitespace-normal">{statusWords(row)}</Badge>
        <WebLink asTag to={`https://github.com/${row.repo}`} title={copy.epicsOpenRepository(locale)}>{row.repo}</WebLink>
        <WebLink asTag to={issueUrl(row)} title={copy.epicsOpenIssueHelp(locale)}>#{row.issue}</WebLink>
        {'epic' in row && row.epic.labels.filter((label) => label.startsWith('solve:') === false).map((label) => <Badge key={label} variant="secondary">{label}</Badge>)}
      </div>
    </div>
  </div>
);
