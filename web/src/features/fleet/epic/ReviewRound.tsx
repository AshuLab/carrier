import { cn } from 'cn';
import { CheckIcon } from '@/components/icons';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../../core/copy/copy.generated.ts';
import type { RoundView } from '../../../core/fleet/epics/rounds.ts';
import type { EpicRow } from '../../../core/fleet/epics/rows.ts';
import { FindingLine } from './FindingLine.tsx';
import { markWords, reviewSteps } from './review-words.ts';

const locale = navigator.language;
const COMMITS = 3;
const colors = { done: 'bg-green-600 text-white', current: 'bg-primary text-primary-foreground', waiting: 'bg-muted text-muted-foreground', stopped: 'bg-amber-600 text-white' };

/** A round of review in its steps, with what it found and what was pushed to fix it. */
export function ReviewRound({ view, row }: { view: RoundView; row: EpicRow }) {
  const { round, blockers } = view;
  return (
    <ol className="flex flex-col gap-3 py-1">
      {reviewSteps(view, row).map(({ state, title, detail, holds }, at) => (
        <li key={at} className="flex gap-2.5 text-sm">
          <span aria-hidden className={cn('flex size-5 shrink-0 items-center justify-center rounded-full text-xs font-semibold [&_svg]:size-3', colors[state])}>{state === 'done' ? <CheckIcon /> : state === 'current' ? <Spinner role="presentation" /> : state === 'stopped' ? '!' : at + 1}</span>
          <div className="min-w-0 flex-1">
            <p className={cn('font-medium', state === 'waiting' && 'text-muted-foreground')}>{title}</p>
            {detail && <p className="text-xs text-muted-foreground">{detail}</p>}
            {holds === 'findings' && (
              <ul className="mt-1">
                {blockers.map(({ blocker, mark, approximate }, one) => <FindingLine key={blocker.id ?? `b${one}`} title={blocker.title} url={blocker.url} mark={markWords(mark)} isFixed={mark === 'fixed'} isApproximate={approximate} />)}
                {round?.observations.map(({ id, title: said, url }, one) => <FindingLine key={id ?? `o${one}`} title={said} url={url} mark={copy.epicsReviewObservation(locale)} isMinor />)}
              </ul>
            )}
            {holds === 'commits' && round!.commits.slice(0, COMMITS).map(({ sha, subject }) => <p key={sha} className="truncate text-xs" title={subject}><span className="font-mono text-muted-foreground">{sha.slice(0, 7)}</span> {subject}</p>)}
            {holds === 'commits' && round!.commits.length > COMMITS && <p className="text-xs text-muted-foreground">{copy.epicsMoreCommits(locale, { count: round!.commits.length - COMMITS })}</p>}
          </div>
        </li>
      ))}
    </ol>
  );
}
