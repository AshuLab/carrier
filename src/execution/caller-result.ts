import { z } from 'zod';

const Sha = z.string().regex(/^[0-9a-f]{40}$/);
const Pr = z.object({ number: z.number().int().positive(), headSha: Sha });
const Id = z.string().min(1).max(64);
const MAX_LIST = 50; // the same cap the `epic` reply puts on a round's blockers
const Resolved = z.array(Id).max(MAX_LIST).optional();
const Finding = z.object({ id: Id.optional(), title: z.string().min(1), url: z.string().url().optional() });
const distinct = (ids: string[]) => new Set(ids).size === ids.length;
/** What only a completed result of the lead reviewer carries: whether it submitted the pull request's formal approval, and where. */
const Approval = z.strictObject({ submitted: z.boolean(), url: z.string().url().optional() });
const noApproval = z.never({ error: 'approval is only for a completed result of the lead' }).optional();
/** The choices an agent offers with its question. A list that does not fit is dropped, never a reason to run again. */
const Options = z.array(z.object({ title: z.string().min(1).max(200), detail: z.string().max(1000).optional() })).min(2).max(4).optional().catch(undefined);
export type AgentOption = { title: string; detail?: string };
const Common = {
  executionId: z.string().min(1),
  repo: z.string().regex(/^[\w.-]+\/[\w.-]+$/),
  epic: z.number().int().positive(),
  stage: z.enum(['ship', 'review', 'fix', 'lead']),
  summary: z.string().min(1),
};

export const CallerResult = z.discriminatedUnion('outcome', [
  z.object({
    ...Common,
    outcome: z.literal('completed'),
    pr: Pr,
    verification: z.object({ ci: z.enum(['passed', 'absent']), evidence: z.string().min(1) }),
    /** Reviewer only: ids of earlier blockers it considers fixed. Optional, so results that predate it still validate. */
    resolved: Resolved,
    /** Reviewer only: findings that do not stop approval (nitpicks, suggestions). Same shape as a blocker; optional. */
    observations: z.array(Finding).max(MAX_LIST).optional(),
    /** Lead only: whether it gave the pull request its formal approval. Optional: the engine does not require it. */
    approval: Approval.optional(),
  }).refine((r) => r.approval === undefined || r.stage === 'lead', { message: 'approval is only for a completed result of the lead' })
    .refine((r) => distinct(r.resolved ?? []), { message: 'resolved has a duplicate id' })
    .refine((r) => distinct((r.observations ?? []).flatMap(({ id }) => id ?? [])), { message: 'two observations share an id' }),
  z.object({
    ...Common,
    outcome: z.literal('changes_requested'),
    stage: z.enum(['review', 'lead']),
    approval: noApproval,
    pr: Pr,
    // `id` is stable across rounds: the reviewer reuses it when a finding persists. Optional, like `resolved`.
    blockers: z.array(Finding).min(1).max(MAX_LIST),
    resolved: Resolved,
  }).refine((r) => distinct(r.blockers.flatMap(({ id }) => id ?? [])), { message: 'two blockers share an id' })
    .refine((r) => distinct([...r.blockers.flatMap(({ id }) => id ?? []), ...(r.resolved ?? [])]), { message: 'resolved has a duplicate id or one that is still a blocker' }),
  z.object({ ...Common, outcome: z.literal('needs_human'), reason: z.string().min(1), options: Options, approval: noApproval }),
]);
export type CallerResult = z.infer<typeof CallerResult>;

/** What a triage or a refine leaves: it opens no pull request and verifies nothing, and its route is read from the issue's labels, not from here (ADR 0113). */
export const TriageResult = z.discriminatedUnion('outcome', [
  z.object({ ...Common, stage: z.enum(['triage', 'refine']), outcome: z.literal('completed'), options: Options }),
  z.object({ ...Common, stage: z.enum(['triage', 'refine']), outcome: z.literal('needs_human'), reason: z.string().min(1), options: Options }),
]);
export type TriageResult = z.infer<typeof TriageResult>;

/** What the engine expected when it launched the execution; the caller repeats it back. */
export type Expected = Pick<CallerResult | TriageResult, 'executionId' | 'repo' | 'epic' | 'stage'>;

export type ParseOutcome<Result = CallerResult> =
  | { ok: true; result: Result }
  // invalid: not a usable result at all. mismatch: well-formed but for a different execution.
  | { ok: false; kind: 'invalid' | 'mismatch'; message: string };

/** `raw` is the file content, or null when the caller left no file. */
export const parseCallerResult = (raw: string | null, expected: Expected) => parseAs(CallerResult, raw, expected);
export const parseTriageResult = (raw: string | null, expected: Expected) => parseAs(TriageResult, raw, expected);

function parseAs<Result extends Expected>(schema: z.ZodType<Result>, raw: string | null, expected: Expected): ParseOutcome<Result> {
  if (raw === null) return { ok: false, kind: 'invalid', message: 'result file is missing' };
  let json: unknown;
  try {
    json = JSON.parse(raw);
  } catch {
    return { ok: false, kind: 'invalid', message: 'result is not valid JSON' };
  }
  const parsed = schema.safeParse(json);
  if (!parsed.success) return { ok: false, kind: 'invalid', message: z.prettifyError(parsed.error) };
  const result = parsed.data;
  for (const key of ['executionId', 'repo', 'epic', 'stage'] as const) {
    if (result[key] !== expected[key]) {
      return { ok: false, kind: 'mismatch', message: `${key} is ${result[key]}, expected ${expected[key]}` };
    }
  }
  return { ok: true, result };
}
