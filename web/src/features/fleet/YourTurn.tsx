import { CheckIcon, CircleCheckIcon, TriangleAlertIcon } from '@/components/icons';
import { EmptyState } from '@/components/EmptyState';
import { LinkRow } from '@/components/LinkRow';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { epicName, type EpicActions } from '../../core/fleet/epics/actions.ts';
import type { EpicAnswers } from '../../core/fleet/epics/answers.ts';
import { yourTurn } from '../../core/fleet/epics/groups.ts';
import type { EpicKey, EpicRow, Snapshot } from '../../core/fleet/epics/rows.ts';
import { epicTitle, shortName } from './epic-words.ts';
import { Counted } from './Count.tsx';
import { stopLine, turnAction } from './home-words.ts';
import { agoWords, type Times } from './time-words.ts';

const locale = navigator.language;
type Props = { rows: EpicRow[]; snapshot: Snapshot; times: Times; isOff?: boolean; actions: EpicActions; answers: EpicAnswers; openEpic(epic: EpicKey): void };

/** The epics that wait for the person, each with what it takes, and the ones that are ready to be tested. */
export function YourTurn({ rows, snapshot, times, isOff = false, actions, answers, openEpic }: Props) {
  const turn = yourTurn(rows);
  const ready = isOff ? [] : rows.filter((row) => row.state === 'ready');
  const { problem } = snapshot;
  const count = turn.length + (problem === null ? 0 : 1);
  if (isOff && count === 0) return null;
  return (
    <>
      <RowGroup title={<Counted title={isOff ? copy.fleetOffYourTurn(locale) : copy.epicsYourTurn(locale)} count={count > 0 ? copy.epicsItems(locale, { count }) : undefined} />}>
        {problem !== null && <Row icon={<TriangleAlertIcon className="text-destructive" />} title={copy.fleetName(locale)} detail={problem} />}
        {turn.map((row) => {
          const action = isOff ? undefined : turnAction(row.epic, snapshot, actions.can);
          return (
            <LinkRow
              key={epicName(row)} open={() => openEpic(row)}
              icon={<TriangleAlertIcon className={row.attention === 'error' ? 'text-destructive' : 'text-amber-500'} />}
              title={epicTitle(row)} detail={[shortName(row), stopLine(row.epic), agoWords(row.since, times)].join(' · ')}
              action={action && (
                <Button variant="outline" size="sm" aria-label={`${action.words}, ${epicTitle(row)}`} onClick={() => {
                  if (action.writes) answers.askFocus(row);
                  openEpic(row);
                }}>{action.words}</Button>
              )}
            />
          );
        })}
        {count === 0 && <EmptyState icon={<CircleCheckIcon />} title={copy.emptyNothingNeedsYouTitle(locale)} line={copy.emptyNothingNeedsYouLine(locale)} />}
      </RowGroup>
      {ready.length > 0 && (
        <RowGroup title={<Counted title={copy.sidebarGroupReadyForTest(locale)} count={copy.epicsItems(locale, { count: ready.length })} />}>
          {ready.map((row) => {
            const { prNumber } = row.epic;
            return <LinkRow key={epicName(row)} icon={<CheckIcon className="text-green-600" />} title={epicTitle(row)} detail={[shortName(row), prNumber != null && copy.sidebarPr(locale, { number: String(prNumber) }), agoWords(row.since, times)].filter(Boolean).join(' · ')} open={() => openEpic(row)} />;
          })}
        </RowGroup>
      )}
    </>
  );
}
