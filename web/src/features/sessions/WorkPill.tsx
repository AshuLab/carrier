import { cn } from 'cn';
import { Dot, type Tone } from '@/components/Dot';
import { LineCounts } from '@/components/LineCounts';
import { GitPullRequestIcon } from '@/components/icons';
import { Badge } from '@/components/ui/badge';
import { Separator } from '@/components/ui/separator';
import { webAddress } from '@/components/WebLink';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { ListedSession } from '../../../../src/client/sessions/sessions.ts';
import { pullRequestLook, type PullRequest } from './session-words.ts';

const locale = navigator.language;

/** The pull request of a session and the lines it changed, in one capsule that shows its fill when its row is pointed at. */
export const WorkPill = ({ pr, diff }: Pick<ListedSession, 'pr' | 'diff'>) => (
  <Badge variant="ghost" className="h-4.5 min-w-0 gap-1.5 text-[0.6875rem] text-muted-foreground group-hover/row:bg-foreground/8 group-data-active/menu-button:bg-foreground/8 hover:text-muted-foreground">
    {pr && <PullRequestLink pr={pr} />}
    {pr && diff && <Separator orientation="vertical" className="my-1 bg-foreground/25" />}
    {diff && <LineCounts {...diff} isQuiet />}
  </Badge>
);

/** It opens on GitHub, over what opens the session. */
function PullRequestLink({ pr }: { pr: PullRequest }) {
  const { tone, words, spoken } = pullRequestLook(pr);
  const says = <><Dot tone={tone === 'quiet' ? 'asleep' : tone} /><span className="truncate">{words}</span></>;
  const href = webAddress(pr.url);
  const look = 'flex min-w-0 items-center gap-1.5';
  if (href === undefined) return <span className={look}>{says}</span>;
  return <a href={href} target="_blank" rel="noreferrer noopener" aria-label={spoken} title={copy.sessionPrOpenHelp(locale, { number: String(pr.number) })} className={`${look} relative z-10 rounded-sm hover:text-foreground`}>{says}</a>;
}

const variants: Partial<Record<Tone, 'success' | 'destructive'>> = { good: 'success', bad: 'destructive' };
/** The same in a page, by the color of its state. */
export function PullRequestBadge({ pr }: { pr: PullRequest }) {
  const { tone, words, spoken } = pullRequestLook(pr);
  const href = webAddress(pr.url);
  return (
    <Badge
      variant={variants[tone] ?? 'secondary'} className={cn('relative z-10 h-4.5 text-[0.6875rem]', tone === 'merged' && 'bg-purple-500/15 text-purple-800 dark:text-purple-300')}
      render={href === undefined ? undefined : <a href={href} target="_blank" rel="noreferrer noopener" aria-label={spoken} title={copy.sessionPrOpenHelp(locale, { number: String(pr.number) })} />}
    >
      <GitPullRequestIcon />{words}
    </Badge>
  );
}
