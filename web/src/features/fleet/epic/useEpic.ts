import { useEffect, useMemo, useSyncExternalStore } from 'react';
import type { EpicActions } from '../../../core/fleet/epics/actions.ts';
import { stopOf, type EpicAnswers } from '../../../core/fleet/epics/answers.ts';
import { quotaStop } from '../../../core/fleet/epics/quota.ts';
import { epicReadings } from '../../../core/fleet/epics/readings.ts';
import { activeOf, type EpicRow } from '../../../core/fleet/epics/rows.ts';
import type { Fleet } from '../../../core/fleet/fleet.ts';
import type { Shown } from '../../../core/fleet/kept.ts';
import type { Preferences } from '../../../../../src/client/preferences/preferences.ts';
import type { FleetConfig } from '../../../core/settings/roles.ts';
import { useResource } from '../../useResource.ts';
import type { Times } from '../time-words.ts';
import { questionOf } from './answer-words.ts';
import { timeline, type TimelineInput } from './timeline.ts';

export type EpicParts = { fleet: Fleet; actions: EpicActions; answers: EpicAnswers; row: EpicRow; shown: Shown; config?: FleetConfig; chosen: Preferences };

/** An epic that is on screen: its steps, what it asks of the person and what they answered. */
export function useEpic({ fleet, actions, answers, row, shown: { snapshot, isOff }, config, chosen }: EpicParts) {
  const { repo, issue } = row;
  const readings = useMemo(() => epicReadings(fleet, { repo, issue }), [fleet, repo, issue]);
  const { value: detail } = useResource(readings.detail);
  const { value: read } = useResource(readings.sessions);
  const history = useMemo(() => read?.sessions.toReversed() ?? [], [read]);
  useSyncExternalStore(answers.subscribe, answers.state);
  useEffect(() => {
    if (isOff === false) actions.refresh({ repo, issue });
  }, [actions, repo, issue, isOff]);

  const isStopping = snapshot.stopping === true;
  const times: Times = { now: snapshot.now, chosen, isHeld: snapshot.paused || isStopping };
  const epic = activeOf(row);
  const stop = epic?.status === 'needs_human' ? stopOf(epic) : undefined;
  const given = stop === undefined ? undefined : answers.answered(row, stop);
  const question = epic && isOff === false && given === undefined && actions.can('resumeWithAnswer') ? questionOf(epic, history) : undefined;
  const quota = epic && isOff === false && isStopping === false ? quotaStop(epic, actions.can, snapshot.now) : undefined;
  const input: TimelineInput = {
    row, history, detail, live: snapshot.sessions, slots: isStopping ? undefined : snapshot.slots, config, answers: answers.listed(row, detail),
    hasBox: question !== undefined, hasChoice: quota !== undefined, isAnswered: given !== undefined, note: given?.note, isOff, isStopping, times,
  };
  return { epic, detail, isRead: read !== undefined, input, steps: timeline(input), box: question && stop !== undefined ? answers.box(row, stop) : undefined, question, quota, given, isStopping, isOff, times };
}
export type ShownEpic = ReturnType<typeof useEpic>;
