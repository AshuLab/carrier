import type { EngineReplies } from '../../../connection/protocol.ts';
import type { Attention, EpicRow } from './rows.ts';

export type EpicDetail = EngineReplies['epic'];
export const pipelineSteps = ['queued', 'ship', 'review', 'ready'] as const;
export type StepState = 'done' | 'current' | 'waiting' | 'cancelled' | Attention;

/** Where an epic is in its four steps. The detail says how far a cancelled one came. */
export function pipeline(row: EpicRow, detail?: EpicDetail): { step: (typeof pipelineSteps)[number]; state: StepState }[] {
  const upTo = (at: number, here: StepState) => pipelineSteps.map((step, index) => ({ step, state: index < at ? ('done' as const) : index === at ? here : ('waiting' as const) }));
  switch (row.state) {
    case 'waiting':
      return upTo(0, 'current');
    case 'ready':
    case 'done':
      return upTo(pipelineSteps.length, 'done');
    case 'cancelled': {
      const shipped = detail?.stages.some(({ stage, endedAt }) => stage === 'ship' && endedAt !== null) === true;
      const reviewed = shipped && detail.rounds.length > 0;
      return upTo(reviewed ? 3 : shipped ? 2 : 1, 'cancelled');
    }
    default:
      return upTo(row.epic.stage === 'review' || row.epic.stage === 'fix' ? 2 : 1, row.state === 'needsYou' ? row.attention : 'current');
  }
}

/** What the details of an epic add up. */
export function epicFigures(row: EpicRow, detail: EpicDetail | undefined, now: number) {
  const active = 'epic' in row && 'stageSince' in row.epic ? row.epic : undefined;
  const startedAt = active?.startedAt ?? detail?.stages.find(({ stage }) => stage !== 'queued')?.startedAt;
  const endedAt = active !== undefined ? now : row.state === 'waiting' ? undefined : row.since;
  const slices = (detail?.slices ?? []).filter(({ state }) => state !== 'skipped');
  const counted = active?.slices != null && active.slices.total > 0 ? active.slices : { done: slices.filter(({ state }) => state === 'closed').length, total: slices.length };
  return {
    startedAt,
    ms: startedAt === undefined || endedAt === undefined ? undefined : endedAt - startedAt,
    slices: counted.total > 0 ? counted : undefined,
    round: active?.round ?? detail?.rounds.at(-1)?.round,
    blockers: active?.blockers ?? detail?.rounds.at(-1)?.blockers.filter(({ mark }) => mark !== 'fixed').length,
    lanes: detail?.worktrees.filter(({ kind }) => kind === 'lane').length,
    agent: active?.stage === 'review' ? active.agents?.reviewer : active?.agents?.author,
    branch: detail?.branch ?? active?.branch ?? undefined,
    pr: detail?.pr ?? undefined,
  };
}
