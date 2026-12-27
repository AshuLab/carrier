import { cn } from 'cn';
import { Badge } from '@/components/ui/badge';
import { webAddress } from '@/components/WebLink';
import * as copy from '../../../core/copy/copy.generated.ts';

const locale = navigator.language;
type Props = { title: string; url: string | null; mark: string; isFixed?: boolean; /** It blocks nothing. */ isMinor?: boolean; /** The mark was told by the title. */ isApproximate?: boolean };

/** Something a review said, with what became of it; its words open the discussion. */
export function FindingLine({ title, url, mark, isFixed, isMinor, isApproximate }: Props) {
  const href = webAddress(url);
  return (
    <li className="flex items-start gap-2 py-0.5 text-sm">
      <span className={cn('min-w-0 flex-1 wrap-anywhere', (isFixed || isMinor) && 'text-muted-foreground')}>
        {href ? <a href={href} target="_blank" rel="noreferrer noopener" title={copy.epicsFindingsOpensDiscussion(locale)} className="underline-offset-3 hover:underline">{title}</a> : title}
      </span>
      <Badge variant={isFixed ? 'success' : isMinor ? 'secondary' : 'warning'} title={isApproximate ? copy.epicsFindingApproximateHelp(locale) : undefined}>{isApproximate && '≈ '}{mark}</Badge>
    </li>
  );
}
