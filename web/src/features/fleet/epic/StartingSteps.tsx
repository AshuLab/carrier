import { CheckIcon } from '@/components/icons';
import { Row, RowGroup } from '@/components/Rows';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { EpicDetail } from '../../../core/fleet/epics/history.ts';
import type { ActiveEpic } from '../../../core/fleet/epics/rows.ts';
import type { Preferences } from '../../../../../src/client/preferences/preferences.ts';
import { clockWords } from '../../../core/preferences/time.ts';
import { useNow } from '../../../hooks/use-now.ts';
import { durationWords } from '../../chat/figures.ts';

const locale = navigator.language;
const marks = {
  done: <CheckIcon role="img" aria-label={copy.lifecycleStepDone(locale)} className="text-green-600" />,
  current: <Spinner aria-label={copy.lifecycleStepInProgress(locale)} />,
  waiting: <span role="img" aria-label={copy.lifecycleStepNotStarted(locale)} className="size-3.5 rounded-full border-2 border-muted-foreground/40" />,
};

/** What happens before the first agent of an epic writes. Its workspace is ready once Fleet tells of a worktree. */
export function StartingSteps({ epic, detail, chosen }: { epic: ActiveEpic; detail?: EpicDetail; chosen: Preferences }) {
  const isReady = (detail?.worktrees.length ?? 0) > 0;
  const now = useNow(isReady === false);
  const branch = detail?.branch || epic.branch;
  const { queuedAt, startedAt } = epic;
  const steps = [
    { state: 'done' as const, title: copy.lifecycleStepQueued(locale), detail: queuedAt != null && startedAt != null && startedAt >= queuedAt && copy.lifecycleStepWaited(locale, { duration: durationWords(startedAt - queuedAt) }), clock: startedAt != null && clockWords(startedAt, chosen, locale) },
    { state: isReady ? ('done' as const) : ('current' as const), title: isReady ? copy.lifecycleStepWorkspaceReady(locale) : copy.lifecycleStepWorkspacePreparing(locale), detail: branch && (isReady ? copy.lifecycleStepWorktree(locale, { branch }) : copy.lifecycleStepBranch(locale, { branch })), clock: isReady === false && startedAt != null && durationWords(Math.max(0, now - startedAt)) },
    { state: isReady ? ('current' as const) : ('waiting' as const), title: copy.lifecycleStepFirstAgent(locale), detail: copy.lifecycleStepOutputHere(locale), clock: undefined },
  ];
  return (
    <RowGroup>
      {steps.map(({ state, title, detail: line, clock }) => <Row key={title} icon={marks[state]} title={title} detail={line}>{clock && <span className="text-xs text-muted-foreground tabular-nums">{clock}</span>}</Row>)}
    </RowGroup>
  );
}
