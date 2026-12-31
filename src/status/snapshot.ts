import { and, asc, count, desc, eq, gte, inArray, isNull, lt, or, sql } from 'drizzle-orm';
import type { EffectiveRepoConfig } from '../config/resolve.ts';
import { latestAuthorSummary, latestBlockers, latestLeadBlockers } from '../orchestration/blockers.ts';
import { agentOfSlot, roundSlots } from '../orchestration/slots.ts';
import type { Labels, StageName } from '../orchestration/github.ts';
import { latestRoundTally, leadApproval } from '../orchestration/round.ts';
import { lastBySlot } from '../orchestration/retry.ts';
import { queueOrder } from '../orchestration/reserve.ts';
import type { Db } from '../storage/db.ts';
import { redact } from '../logging/redact.ts';
import { executions, slotOf, type Slot } from '../storage/executions.ts';
import { epics } from '../storage/schema.ts';
import type { ControlSnapshot, EpicOptions, PanelAgent, PanelAgents, PanelEpic, PanelReviewers, PanelSession } from './types.ts';

const agentOf = ({ harness, model, provider }: EffectiveRepoConfig['agents']['author']): PanelAgent => ({ harness, model, provider: provider ?? null });
/** An extra reviewer beside its harness, model and provider: its key, name and type, which an epic saved before the names lacks. */
const extraAgentOf = (extra: NonNullable<EffectiveRepoConfig['agents']['extraReviewers']>[number]): PanelAgent => ({ ...agentOf(extra), ...(typeof extra.key === 'string' && { key: extra.key, name: extra.name, type: extra.type }) });
/** The app's stage is a strict enum of three: the lead's is a review, and a triage and a refine are a ship, each with its own field. */
const shownStage = (stage: StageName) =>
  stage === 'lead' ? { stage: 'review' as const, lead: true as const } : stage === 'triage' || stage === 'refine' ? { stage: 'ship' as const, preparing: stage } : { stage };
const agentsOf = (config: EffectiveRepoConfig): PanelAgents => ({ author: agentOf(config.agents.author), reviewer: agentOf(config.agents.reviewer), ...(config.agents.leadReviewer && { lead: agentOf(config.agents.leadReviewer) }) });

/** The options of an epic as the panel and the epic's reply list them; undefined for one saved before options existed. */
export const optionsOf = ({ config, authorOption, reviewerOption }: { config: EffectiveRepoConfig | null; authorOption: string | null; reviewerOption: string | null }): EpicOptions | undefined => {
  const directory = config?.providers ?? config?.options;
  const { extraReviewers = [], leadReviewer } = config?.agents ?? {};
  const keyed = extraReviewers.filter((extra) => typeof extra.key === 'string'); // an epic saved before the names has none
  return directory && { names: Object.keys(directory), author: authorOption, reviewer: reviewerOption, ...(keyed.length > 0 && { extraReviewers: Object.fromEntries(keyed.map((extra) => [extra.key, extra.option ?? null])) }), ...(leadReviewer && { lead: leadReviewer.option ?? null }) };
};

/** One row per watched repo: the agents it resolves to and its last poll (not checked yet: null and ok). */
export function watchedOf(repos: EffectiveRepoConfig[], lastCheck: (repo: string) => { at: number; ok: boolean; error: string | null } | undefined): ControlSnapshot['watched'] {
  return repos.map((r) => {
    const check = lastCheck(r.name);
    return { repo: r.name, lastCheckedAt: check?.at ?? null, ok: check?.ok ?? true, error: check?.error ?? null, agents: agentsOf(r) };
  });
}

const maxNoVerdictWhy = 200;

/** A field that is there only when it has a value. */
const spread = <K extends string, V>(key: K, value: V | undefined) => (value === undefined ? {} : ({ [key]: value } as Record<K, V>));

/** How the epic's latest decided round came out, for an epic with several reviewers that has one: the reason of each reviewer with no verdict is redacted, since an agent wrote it. */
const reviewersOf = (db: Db, epic: { id: number; startedAt: number | null; config: EffectiveRepoConfig | null }): PanelReviewers | undefined => {
  const slots = roundSlots(epic.config);
  const tally = slots.length > 1 ? latestRoundTally(db, epic, slots) : undefined;
  return tally && { given: tally.given, of: tally.of, none: tally.none.map(({ slot, why }) => ({ slot, why: redact(why).slice(0, maxNoVerdictWhy) })) };
};

const maxBlockerTitles = 10;
const maxBlockerTitleLength = 200;

const maxSummaryLength = 1000;

/** Who defends what on a disagreement; agents wrote it all, so it is redacted and bounded. */
const positionsOf = (db: Db, epic: { id: number; startedAt: number | null; config: EffectiveRepoConfig | null; needsHumanKind: string | null }, maxReviews: number): PanelEpic['positions'] => {
  if (epic.needsHumanKind !== 'review_limit' && epic.needsHumanKind !== 'lead_limit') return undefined;
  const open = epic.needsHumanKind === 'lead_limit'
    ? latestLeadBlockers(db, epic.id).map(({ title }) => ({ title, reviewer: 'lead' as const }))
    : latestBlockers(db, epic, { tagged: true }) as { title: string; reviewer: Slot }[];
  const order = roundSlots(epic.config);
  const slot = order.find((s) => open.some((b) => b.reviewer === s)) ?? open[0]?.reviewer;
  if (slot === undefined) return undefined;
  const nameOf = (s: Slot) => epic.config?.agents.extraReviewers?.find((extra) => extra.key === s)?.name;
  const rank = (s: Slot) => (s === slot ? -1 : order.indexOf(s));
  const blockers = open.toSorted((a, b) => rank(a.reviewer) - rank(b.reviewer)).slice(0, maxBlockerTitles)
    .map(({ title, reviewer }) => redact(reviewer === slot ? title : `${nameOf(reviewer) ?? reviewer}: ${title}`).slice(0, maxBlockerTitleLength));
  const summary = latestAuthorSummary(db, epic);
  return { reviewer: { slot, ...spread('name', nameOf(slot)), blockers }, author: summary === null ? null : { summary: redact(summary).slice(0, maxSummaryLength) }, ...(epic.needsHumanKind === 'review_limit' && { more: maxReviews }) };
};

/**
 * What the panel shows, read from SQLite: slots, the queue (oldest first) and each epic that is running or waiting for a person.
 * What the engine does not keep in SQLite comes in through the optional inputs and is empty (null or []) without them.
 */
export function buildSnapshot(
  db: Db,
  {
    now, maxConcurrentEpics, maxReviews, finishedWindowDays, startedAt, repos, nextCheckAt, problem, paused, stopping, slices,
    version, pollIntervalMs, labels, rateLimit = null, watched = [], lastEvent = () => null,
  }: {
    now: number; maxConcurrentEpics: number; maxReviews: number; finishedWindowDays: number; startedAt: number; repos: number; nextCheckAt: number | null; problem: string | null; paused: boolean;
    /** A stop when finished is under way. */
    stopping?: boolean;
    slices: (repo: string, issue: number) => PanelEpic['slices'];
    version: string;
    pollIntervalMs: number;
    labels: Labels;
    rateLimit?: ControlSnapshot['engine']['rateLimit'];
    watched?: ControlSnapshot['watched'];
    /** The newest event of an execution. */
    lastEvent?: (executionId: string) => PanelSession['last'];
  },
): ControlSnapshot {
  const busy = db.select({ n: count() }).from(epics).where(eq(epics.status, 'running')).get()!.n;
  // What triage decided, from the stages that ran and the one asked for: came in through triage and never went on to refine.
  const single = (e: { id: number; stage: string | null; resumeStage: string | null }) => {
    const stages = [e.stage, e.resumeStage, ...db.selectDistinct({ stage: executions.stage }).from(executions).where(and(eq(executions.epicId, e.id), inArray(executions.stage, ['triage', 'refine']))).all().map((x) => x.stage)];
    return stages.includes('triage') && !stages.includes('refine') ? { single: true as const } : {};
  };
  const stagesOf = { id: epics.id, stage: epics.stage, resumeStage: epics.resumeStage };
  const queue = db.select({ ...stagesOf, repo: epics.repo, issue: epics.issue, title: epics.title, queuedAt: epics.queuedAt }).from(epics).where(eq(epics.status, 'queued')).orderBy(...queueOrder).all()
    .map(({ repo, issue, title, queuedAt, ...e }) => ({ repo, issue, title, queuedAt, ...single(e) }));
  const shown = db.select().from(epics).where(inArray(epics.status, ['running', 'needs_human'])).orderBy(asc(epics.id)).all();
  // The execution an epic names is the newest of the author or of the mandatory reviewer: which other reviewer ended last does not move it.
  const lastExecution = (epicId: number) => db.select({ id: executions.executionId }).from(executions).where(and(eq(executions.epicId, epicId), or(isNull(executions.reviewer), eq(executions.reviewer, 'reviewer')))).orderBy(desc(executions.startedAt), sql`rowid desc`).limit(1).get()?.id ?? null;
  const done = db.select({ ...stagesOf, repo: epics.repo, issue: epics.issue, title: epics.title, labels: epics.labels, prNumber: epics.prNumber, finishedAt: epics.finishedAt, unansweredObservations: epics.unansweredObservations, unansweredReason: epics.unansweredReason, startedAt: epics.startedAt, config: epics.config, reviewedSha: epics.reviewedSha, approvedSha: epics.approvedSha }).from(epics).where(eq(epics.status, 'ready_for_test')).orderBy(desc(epics.finishedAt)).limit(5).all()
    .map(({ id, stage, resumeStage, labels, unansweredObservations, unansweredReason, startedAt, config, reviewedSha, approvedSha, ...rest }) => ({ ...rest, ...single({ id, stage, resumeStage }), labels: labels ?? [], executionId: lastExecution(id), ...(reviewedSha !== null && { reviewedSha }), ...(approvedSha !== null && { approvedSha, ...spread('leadApproval', leadApproval(db, { id, startedAt })) }), ...(unansweredObservations !== null && unansweredReason !== null && { unansweredObservations: { count: unansweredObservations, reason: unansweredReason } }), ...spread('reviewers', reviewersOf(db, { id, startedAt, config })) }));
  const finished = db.select({ ...stagesOf, repo: epics.repo, issue: epics.issue, title: epics.title, labels: epics.labels, prNumber: epics.prNumber, finishedAt: epics.finishedAt, status: epics.status, cancelReason: epics.cancelReason, cancelKind: epics.cancelKind }).from(epics)
    .where(and(inArray(epics.status, ['merged', 'cancelled']), gte(epics.finishedAt, now - finishedWindowDays * 86_400_000), or(isNull(epics.dismissedAt), lt(epics.dismissedAt, epics.finishedAt)))).orderBy(desc(epics.finishedAt)).all()
    .map(({ id, stage, resumeStage, labels, finishedAt, status, cancelReason, cancelKind, ...rest }) => ({ ...rest, ...single({ id, stage, resumeStage }), labels: labels ?? [], finishedAt: finishedAt!, status: status as 'merged' | 'cancelled', cancelReason: status === 'cancelled' ? cancelReason : null, cancelKind: status === 'cancelled' ? cancelKind : null, executionId: lastExecution(id) }));
  // A restart marks the role that failed, which says more than the stage when the review had several: the slot of the execution of the attempt that failed, else the last one.
  const optionsWithFailed = (e: Parameters<typeof optionsOf>[0] & { id: number; status: string; startedAt: number | null }) => {
    const options = optionsOf(e);
    if (e.status !== 'needs_human' || (options?.extraReviewers === undefined && options?.lead === undefined)) return options;
    const lasts = lastBySlot(db, e).sort((a, b) => b.startedAt - a.startedAt);
    const stopped = lasts.find((last) => last.failureKind !== null) ?? lasts[0];
    const failed: EpicOptions['failed'] = (stopped && slotOf(stopped)) || 'author';
    return { ...options!, failed };
  };
  const epicAgents = (e: { config: EffectiveRepoConfig | null }): PanelAgents | null => {
    const extra = e.config?.agents.extraReviewers ?? [];
    return e.config && { ...agentsOf(e.config), ...(extra.length > 0 && { extraReviewers: extra.map(extraAgentOf) }) };
  };
  // A session for each running execution of a running epic, in the order they were launched; the harness and the model are the ones the execution ran with, and the saved role's agent only for a row that has none.
  const sessions = shown.flatMap((e) => {
    if (e.status !== 'running') return [];
    const running = db.select({ executionId: executions.executionId, stage: executions.stage, reviewer: executions.reviewer, startedAt: executions.startedAt, harness: executions.harness, model: executions.model }).from(executions)
      .where(and(eq(executions.epicId, e.id), eq(executions.status, 'running'))).orderBy(asc(executions.startedAt), sql`rowid asc`).all();
    return running.flatMap((run) => {
      const slot = slotOf(run);
      const saved = e.config && agentOfSlot(e.config, slot);
      const harness = (run.harness ?? saved?.harness) as PanelAgent['harness'] | undefined;
      if (harness === undefined) return [];
      return [{ executionId: run.executionId, repo: e.repo, issue: e.issue, ...shownStage(run.stage), round: e.round, harness, model: run.model ?? saved?.model ?? '', ...(slot !== null && { reviewer: slot }), startedAt: run.startedAt, last: lastEvent(run.executionId) }];
    });
  });
  return {
    now,
    startedAt,
    repos,
    nextCheckAt,
    problem,
    paused,
    ...(stopping && { stopping: true as const }),
    labels,
    done,
    slots: { busy, total: maxConcurrentEpics },
    queue,
    engine: { version, pollIntervalMs, maxConcurrentEpics, rateLimit },
    watched,
    sessions,
    finished,
    epics: shown.map((e) => {
      const blockers = [...latestBlockers(db, e), ...latestLeadBlockers(db, e.id)]; // the lead's open ones too, while the author fixes them
      return {
        repo: e.repo,
        issue: e.issue,
        status: e.status as 'running' | 'needs_human',
        ...(e.stage === null ? { stage: null } : shownStage(e.stage)),
        ...single(e),
        ...(e.stage === 'fix' && e.leadRound !== null && { leadFix: true as const }),
        round: e.round,
        maxReviews: e.roundLimit ?? maxReviews,
        blockers: blockers.length,
        stageSince: e.stageStartedAt ?? e.startedAt ?? now,
        lastActivityAt: e.lastActivityAt,
        issueUrl: `https://github.com/${e.repo}/issues/${e.issue}`,
        prUrl: e.prNumber === null ? null : `https://github.com/${e.repo}/pull/${e.prNumber}`,
        lastError: e.lastError,
        needsHumanReason: e.needsHumanReason,
        ...(e.needsHumanCode !== null && { needsHumanCode: e.needsHumanCode, needsHumanParams: e.needsHumanParams ?? {} }),
        ...(e.status === 'needs_human' && e.needsHumanOptions && { needsHumanOptions: e.needsHumanOptions.map(({ title, detail }) => ({ title: redact(title), ...(detail !== undefined && { detail: redact(detail) }) })) }),
        ...(e.status === 'needs_human' && spread('positions', positionsOf(db, e, maxReviews))),
        slices: slices(e.repo, e.issue),
        executionId: lastExecution(e.id),
        title: e.title,
        labels: e.labels ?? [],
        queuedAt: e.queuedAt,
        startedAt: e.startedAt,
        finishedAt: e.finishedAt,
        branch: e.branch,
        workspace: e.workspace,
        needsHumanKind: e.needsHumanKind,
        blockerTitles: blockers.slice(0, maxBlockerTitles).map((b) => b.title.slice(0, maxBlockerTitleLength)),
        agents: epicAgents(e),
        options: optionsWithFailed(e),
        ...spread('reviewers', reviewersOf(db, e)),
        ...(e.reviewedSha !== null && { reviewedSha: e.reviewedSha }),
        ...(e.approvedSha !== null && { approvedSha: e.approvedSha, ...spread('leadApproval', leadApproval(db, e)) }),
        ...(e.status === 'needs_human' && e.needsHumanKind === 'usage_limit' && e.quotaBackAt !== null && { quotaBackAt: e.quotaBackAt }),
        ...(e.resumeAt !== null && { resumeAt: e.resumeAt }),
        ...(e.status === 'running' && e.retryAt !== null && { retryAt: e.retryAt }),
      };
    }),
  };
}
