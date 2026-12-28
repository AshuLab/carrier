import { cn } from 'cn';
import { ArrowLeftRightIcon, DownloadIcon, FolderIcon, GitBranchIcon, RefreshCwIcon, type Icon } from '@/components/icons';
import { Row, RowGroup } from '@/components/Rows';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { SendStep } from '../../core/new-session/send-steps.ts';

const locale = navigator.language;

function wordsOf(step: SendStep): { icon: Icon; title: string; detail: string } {
  switch (step.does) {
    case 'download': return { icon: DownloadIcon, title: copy.newSessionStepDownload(locale), detail: copy.newSessionStepDownloadText(locale, { repo: step.repo, folder: step.into }) };
    case 'update': return { icon: RefreshCwIcon, title: copy.newSessionStepUpdate(locale), detail: copy.newSessionStepUpdateText(locale, { repo: step.repo }) };
    case 'change': return { icon: ArrowLeftRightIcon, title: copy.newSessionStepBranchChange(locale), detail: copy.newSessionStepBranchChangeText(locale, { from: step.from ?? copy.newSessionDetachedHead(locale), to: step.to }) };
    case 'fetch': return { icon: DownloadIcon, title: copy.newSessionStepFetch(locale, { ref: step.ref }), detail: copy.newSessionStepFetchText(locale, { remote: 'origin' }) };
    case 'cut': return { icon: GitBranchIcon, title: copy.newSessionStepCreate(locale), detail: (step.isClone ? copy.newSessionStepCreateTextClone : copy.newSessionStepCreateText)(locale, { name: `carrier/${step.name || '<name>'}`, ref: step.ref }) };
  }
}

/** What sending the message will do before the agent starts; `note` is what it makes for a place that does not exist yet. */
export function SendSteps({ steps, note, className }: { steps: SendStep[]; note?: string; className?: string }) {
  if (note) return <p className={cn('flex items-center gap-2 text-sm text-muted-foreground', className)}><FolderIcon className="size-4 shrink-0" /><span className="wrap-anywhere">{note}</span></p>;
  if (steps.length === 0) return null;
  return (
    <RowGroup className={className}>
      {steps.map((step) => {
        const { icon: Drawn, title, detail } = wordsOf(step);
        return <Row key={step.does} icon={<Drawn />} title={title} detail={detail} />;
      })}
    </RowGroup>
  );
}
