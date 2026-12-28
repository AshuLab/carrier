import { FolderIcon, GitBranchIcon, Trash2Icon } from '@/components/icons';
import { Row } from '@/components/Rows';
import { ShareDot } from '@/components/ShareBar';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Checkbox } from '@/components/ui/checkbox';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { canPick, canRemove, type CheckedRef, type ProjectRef } from '../../../core/projects/project-refs.ts';
import { refTitle } from '../../../core/projects/ref-questions.ts';
import { sizeWords, verdictWords } from './project-words.ts';
import { pickRefusal, refFacts, refOwner } from './ref-words.ts';

const locale = navigator.language;
type Props = {
  listed: ProjectRef;
  checked?: CheckedRef;
  age?: string;
  bytes?: number;
  /** The color of its part of the bar. */
  dot?: string;
  problem?: string;
  isRemoving: boolean;
  /** Whether it is picked to go with others; undefined where nothing is picked. */
  isPicked?: boolean;
  pick?(on: boolean): void;
  remove(): void;
  /** Shows its folder, when it is on this machine. */
  show?(path: string): void;
};

/** A worktree or a branch: whose it is, where its work stands, whether it can go, and taking it away. */
export function RefRow({ listed, checked, age, bytes, dot, problem, isRemoving, isPicked, pick, remove, show }: Props) {
  const ref = checked ?? listed;
  const { where, path, isDefault } = ref;
  const name = refTitle(ref, locale);
  const verdict = checked && !isDefault && where !== 'main' ? verdictWords(checked) : undefined;
  const refusal = pickRefusal(ref);
  const pullRequest = checked?.pullRequest;
  const words = copy.projectsRemoveWorktreeLabel(locale, { branch: name });
  return (
    <Row
      title={<span className="flex min-w-0 items-center gap-2 font-mono text-xs">{pick && <Checkbox className="after:-inset-x-2" aria-label={copy.projectsRefsSelect(locale, { name })} title={refusal} disabled={canPick(ref) === false || checked === undefined || isRemoving} checked={isPicked === true} onCheckedChange={pick} />}{where === 'worktree' || where === 'main' ? <FolderIcon className="size-3.5 shrink-0" /> : <GitBranchIcon className="size-3.5 shrink-0" />}<span className="wrap-anywhere">{name}</span></span>}
      detail={<>{[refOwner(ref), age].filter(Boolean).join(' · ')}<br />{isRemoving ? copy.projectsRefsRemoving(locale) : [...refFacts(ref, checked), ...(checked ? [] : [copy.projectsRefsCheckingOne(locale)])].join(' · ')}</>}
      problem={problem}
    >
      {pullRequest && <a className="text-xs underline underline-offset-3" href={pullRequest.url} target="_blank" rel="noreferrer noopener">#{pullRequest.number}</a>}
      {verdict && <Badge variant={checked?.verdict === 'safe' ? 'success' : checked?.verdict === 'unsaved' ? 'warning' : checked?.verdict === 'inUse' || checked?.verdict === 'inReview' ? 'info' : 'secondary'}>{verdict}</Badge>}
      {bytes !== undefined && <span className="flex items-center gap-1.5 text-xs text-muted-foreground tabular-nums">{dot && <ShareDot color={dot} />}{sizeWords(bytes)}</span>}
      {show && path && <Button size="icon-sm" variant="ghost" aria-label={copy.watchingReveal(locale)} title={copy.watchingReveal(locale)} onClick={() => show(path)}><FolderIcon /></Button>}
      {(where !== 'main' || canRemove(ref)) && <Button size="icon-sm" variant="ghost" aria-label={words} title={ref.locked ? refusal : where === 'worktree' ? copy.projectsRefsRemoveWorktreeHelp(locale) : copy.projectsRefsDeleteBranchHelp(locale)} disabled={isRemoving || canRemove(ref) === false} onClick={remove}>{isRemoving ? <Spinner /> : <Trash2Icon />}</Button>}
    </Row>
  );
}
