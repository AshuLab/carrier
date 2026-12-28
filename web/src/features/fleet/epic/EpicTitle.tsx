import { Badge } from '@/components/ui/badge';
import { GitHubIcon } from '@/components/icons';
import { Spinner } from '@/components/ui/spinner';
import { WebLink } from '@/components/WebLink';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { EpicDetail } from '../../../core/fleet/epics/history.ts';
import type { EpicRow } from '../../../core/fleet/epics/rows.ts';
import { epicTitle, issueUrl, statusOf } from '../epic-words.ts';
import type { Times } from '../time-words.ts';
import { pullRequestOf } from './panel-words.ts';
import { TimelineMark } from './TimelineMark.tsx';
import type { TimelineStep } from './timeline.ts';

const locale = navigator.language;
const marks: Record<Exclude<EpicRow['state'], 'running'>, TimelineStep['state']> = { needsYou: 'stopped', resting: 'waiting', waiting: 'queued', ready: 'done', done: 'done', cancelled: 'cancelled' };
type Props = { row: EpicRow; detail?: EpicDetail; times: Times; isOff: boolean };

/** What the epic is and how it stands, with its repository, its issue, its pull request and the labels that are not Fleet's own. */
export function EpicTitle({ row, detail, times, isOff }: Props) {
  const { words, tone } = statusOf(row, times, isOff);
  const pr = pullRequestOf(row, detail);
  const labels = 'epic' in row ? (row.epic.labels ?? []).filter((label) => /^(solve|carrier):/.test(label) === false) : [];
  return (
    <div className="flex items-start gap-4">
      {row.state === 'running' && isOff === false ? <Spinner role="presentation" className="size-5 shrink-0 text-blue-600" /> : <span aria-hidden className="flex"><TimelineMark step={{ state: row.state === 'running' ? 'waiting' : marks[row.state], attention: row.state === 'needsYou' ? row.attention : undefined }} /></span>}
      <div className="flex min-w-0 flex-col gap-2">
        <h2 className="line-clamp-2 text-[1.0625rem] leading-5 font-semibold">{epicTitle(row)}</h2>
        <div className="flex flex-wrap items-center gap-2">
          <Badge variant={tone} className="h-auto shrink gap-1.5 whitespace-normal"><span aria-hidden className="size-1.5 shrink-0 rounded-full bg-current" />{words}</Badge>
          <WebLink asTag to={`https://github.com/${row.repo}`} title={copy.epicsOpenRepository(locale)}><GitHubIcon />{row.repo}</WebLink>
          <WebLink asTag to={issueUrl(row)} title={copy.epicsOpenIssueHelp(locale)}>#{row.issue}</WebLink>
          {pr && <WebLink asTag to={pr.url} title={copy.epicsOpenPullRequestHelp(locale)}>{copy.sidebarPr(locale, { number: String(pr.number) })}</WebLink>}
          {row.single && <Badge variant="secondary">{copy.sidebarSingleIssue(locale)}</Badge>}
          {labels.map((label) => <Badge key={label} variant="secondary">{label}</Badge>)}
        </div>
      </div>
    </div>
  );
}
