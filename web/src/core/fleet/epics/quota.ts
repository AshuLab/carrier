import type { EngineRequest } from '../../../../../src/client/connection/protocol.ts';
import { isResting, type ActiveEpic } from './rows.ts';

type Resume = Extract<EngineRequest, { cmd: 'resumeEpic' }>;
/** Another account for the role that ran out. */
export type QuotaMove = Pick<Resume, 'author' | 'reviewer' | 'lead' | 'extraReviewers' | 'from'>;
export type QuotaChoice = { do: 'wait' } | { do: 'move'; to: string; move: QuotaMove };
/** What can be done about an epic that ran out of quota. */
export type QuotaStop = { /** The account that ran out, when Fleet says it. */ account?: string; backAt?: number; isBack: boolean; choices: QuotaChoice[] };
type Can = (request: 'waitForQuota' | 'resumeFromStage' | 'resumeReviewerOptions') => boolean;

export function paramOf({ needsHumanParams }: ActiveEpic, name: string): string | undefined {
  const value = needsHumanParams?.[name];
  return typeof value === 'string' && value !== '' ? value : undefined;
}

function moveTo(option: string, roles: string[], { preparing, lead, stage }: ActiveEpic, can: Can): QuotaMove | undefined {
  // Fleet takes no `from` for the lead: its stop goes back through the reviewers, as a person's resume does
  const from = preparing !== undefined || can('resumeFromStage') === false ? undefined : lead ? 'review' : stage === 'review' || stage === 'fix' ? stage : undefined;
  const move: QuotaMove = { ...(from && { from }) };
  for (const role of roles) {
    if (role === 'author' || role === 'reviewer') move[role] = option;
    else if (can('resumeReviewerOptions') === false) return undefined;
    else if (role === 'lead') move.lead = option;
    else move.extraReviewers = { ...move.extraReviewers, [role]: option };
  }
  return move;
}

/** Undefined when there is nothing to choose: it is not stopped on its quota or waits already, it was an error of the provider, or this Fleet cannot be asked to wait. */
export function quotaStop(epic: ActiveEpic, can: Can, now: number): QuotaStop | undefined {
  if (can('waitForQuota') === false || epic.needsHumanKind !== 'usage_limit' || epic.status !== 'needs_human' || isResting(epic) || paramOf(epic, 'cause') === 'serverError') return undefined;
  const account = paramOf(epic, 'option');
  const backAt = epic.quotaBackAt;
  // every role that ran out, of a round of several; an older Fleet names only the first
  const roles = paramOf(epic, 'roles')?.split(',') ?? [paramOf(epic, 'role') ?? []].flat();
  const spent = new Set([account, ...(paramOf(epic, 'ranOut') ?? '').split(', ').map((one) => one.split(' ')[0]), ...(paramOf(epic, 'outOptions')?.split(',') ?? [])]);
  const moves = roles.length === 0 ? [] : (epic.options?.names ?? []).filter((name) => spent.has(name) === false).flatMap((to): QuotaChoice[] => {
    const move = moveTo(to, roles, epic, can);
    return move ? [{ do: 'move', to, move }] : [];
  });
  const choices: QuotaChoice[] = [...(backAt === undefined ? [] : [{ do: 'wait' } as const]), ...moves];
  return choices.length === 0 ? undefined : { account, backAt, isBack: backAt !== undefined && backAt <= now, choices };
}
