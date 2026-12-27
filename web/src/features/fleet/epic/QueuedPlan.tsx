import { Row, RowGroup } from '@/components/Rows';
import * as copy from '../../../core/copy/copy.generated.ts';
import type { EpicRow, Snapshot } from '../../../core/fleet/epics/rows.ts';
import { agentName } from '../home-words.ts';

const locale = navigator.language;

/** What an epic that waits will do once it starts, and when that is. */
export function QueuedPlan({ row, snapshot: { slots, watched } }: { row: Extract<EpicRow, { state: 'waiting' }>; snapshot: Snapshot }) {
  const agents = watched.find(({ repo }) => repo === row.repo)?.agents;
  const room = { ...slots, ahead: row.place - 1 };
  const steps = [
    { name: copy.sessionPlaceShip(locale), agent: agents?.author, line: copy.epicsPlanShip(locale) }, { name: copy.sessionPlaceReview(locale), agent: agents?.reviewer, line: copy.epicsPlanReview(locale) },
    { name: copy.sessionPlaceFix(locale), agent: agents?.author, line: copy.epicsPlanFix(locale) }, { name: copy.epicsStepReady(locale), line: copy.epicsPlanReady(locale) },
  ];
  return (
    <RowGroup title={copy.epicsPlanHeading(locale)} note={slots.busy < slots.total ? copy.epicsPlanSlotFree(locale, room) : copy.epicsPlanSlotsBusy(locale, room)}>
      {steps.map(({ name, agent, line }, at) => (
        <Row key={name} icon={<span className="text-xs font-semibold">{at + 1}</span>} title={name} detail={line}>
          {agent && <span className="text-xs text-muted-foreground">{agentName(agent.harness)} · {agent.model}</span>}
        </Row>
      ))}
    </RowGroup>
  );
}
