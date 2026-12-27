import { MessagesSquareIcon } from '@/components/icons';
import { EmptyLine, EmptyState } from '@/components/EmptyState';
import { FoldCard } from '@/components/FoldCard';
import { RowGroup } from '@/components/Rows';
import { webAddress } from '@/components/WebLink';
import { Badge } from '@/components/ui/badge';
import * as copy from '../../../core/copy/copy.generated.ts';
import type { EpicDetail } from '../../../core/fleet/epics/pipeline.ts';
import { epicRounds, type RoundView } from '../../../core/fleet/epics/rounds.ts';
import type { EpicRow } from '../../../core/fleet/epics/rows.ts';
import { ReviewRound } from './ReviewRound.tsx';
import { roundTag } from './review-words.ts';

const locale = navigator.language;
function Tag({ view }: { view: RoundView }) {
  const { words, tone } = roundTag(view);
  return <>{view.change !== undefined && <span>{view.change < 0 ? '↓' : '↑'} {Math.abs(view.change)}</span>}<Badge variant={tone}>{words}</Badge></>;
}

/** The round of review to look at now, the ones before, and what was said on the pull request. */
export function ReviewTab({ row, detail }: { row: EpicRow; detail?: EpicDetail }) {
  const { current, earlier } = epicRounds(row, detail);
  const max = row.state === 'running' || row.state === 'needsYou' ? row.epic.maxReviews : undefined;
  const isGuessed = [current, ...earlier].some((view) => view?.blockers.some(({ approximate }) => approximate));
  return (
    <div className="flex flex-col gap-4">
      {current ? (
        <>
          <p className="px-1 text-xs text-muted-foreground">{max === undefined ? copy.epicsReviewRound(locale, { round: current.number }) : copy.epicsReviewHeadlineOf(locale, { round: current.number, max })}</p>
          <FoldCard title={<span className="font-medium">{copy.epicsReviewHeading(locale, { kind: current.state === 'approved' ? 'result' : 'now', round: current.number })}</span>} time={<Tag view={current} />} startsOpen><ReviewRound view={current} row={row} /></FoldCard>
        </>
      ) : <EmptyState icon={<MessagesSquareIcon />} title={earlier.length > 0 ? copy.epicsReviewNotStartedAgain(locale) : copy.emptyReviewNotStartedTitle(locale)} line={copy.emptyReviewNotStartedLine(locale)} />}
      {earlier.length > 0 && (
        <section className="flex flex-col gap-2">
          <h3 className="px-1 text-xs text-muted-foreground">{copy.epicsReviewHistory(locale)}</h3>
          {earlier.map((view) => <FoldCard key={view.id} title={copy.sessionPlaceRound(locale, { round: String(view.number) })} time={<Tag view={view} />}><ReviewRound view={view} row={row} /></FoldCard>)}
        </section>
      )}
      {isGuessed && <p className="px-1 text-xs text-muted-foreground">{copy.epicsReviewApproximate(locale)}</p>}
      {detail && (detail.pr !== null || detail.threads.length > 0) && <Threads detail={detail} />}
    </div>
  );
}

function Threads({ detail: { threads, threadsTruncated } }: { detail: EpicDetail }) {
  const rows = [...threads.filter(({ resolved }) => resolved === false), ...threads.filter(({ resolved }) => resolved)];
  return (
    <RowGroup title={copy.epicsThreadsTitle(locale)} note={threadsTruncated && copy.epicsThreadsPartial(locale)}>
      {rows.length === 0 && <EmptyLine>{copy.epicsThreadsNone(locale)}</EmptyLine>}
      {rows.map(({ id, author, bot, path, line, resolved, outdated, firstLine, url }) => {
        const name = author ?? copy.epicsThreadUnknown(locale);
        return (
          <a key={id} href={webAddress(url)} target="_blank" rel="noreferrer noopener" title={copy.epicsFindingsOpensDiscussion(locale)} className="flex flex-col gap-1 px-3 py-2.5 text-sm outline-none hover:bg-muted/50 focus-visible:ring-3 focus-visible:ring-ring/50">
            <span className="flex items-center gap-1.5"><span className="min-w-0 flex-1 truncate font-medium">{bot ? copy.epicsThreadBot(locale, { name }) : name}</span>{(outdated || line === null) && <Badge variant="outline">{copy.epicsThreadOutdated(locale)}</Badge>}<Badge variant={resolved ? 'success' : 'warning'}>{resolved ? copy.epicsThreadResolved(locale) : copy.epicsThreadUnresolved(locale)}</Badge></span>
            <span className="truncate font-mono text-xs text-muted-foreground">{line === null ? path : `${path}:${line}`}</span>
            {firstLine && <span className="line-clamp-2 text-xs">{firstLine}</span>}
          </a>
        );
      })}
    </RowGroup>
  );
}
