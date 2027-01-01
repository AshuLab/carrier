import { z } from 'zod';
import { repoNamePattern } from '../config/schema.ts';
import type { TextParams } from '../orchestration/text-params.ts';
import { projectNamePattern } from './projects.ts';
import type { ConnectedDevice } from '../protocol/messages.ts';
import { references } from './references.ts';

// Never a leading dash (it would be an option of git) nor whitespace.
const branch = z.string().min(1).max(1000).regex(/^[^-\s][^\s]*$/);
/** A new empty project (`git init` in the projects folder). Its `kind` on the wire is `project`. */
export const newProjectKind = 'project';
/** A scratch session (ADR 0105): the host makes a folder of its own for it when the first message is sent, so the plan names none. */
export const scratchKind = 'scratch';
const workspace = z.discriminatedUnion('kind', [
  z.strictObject({ kind: z.literal('folder'), folder: z.string().min(1) }),
  z.strictObject({ kind: z.literal('repo'), repo: z.string().regex(repoNamePattern) }),
  z.strictObject({ kind: z.literal(newProjectKind), name: z.string().regex(projectNamePattern) }),
  z.strictObject({ kind: z.literal(scratchKind) }),
]);

/**
 * What a new session is before it exists: where it works, which agent, and the first message. The host prepares it when it is sent.
 * A plan that names no `agent` starts with the host's own (`newSession` of `sessions.json`, ADR 0080): its agent, model, reasoning and access, under the `options` the plan gives.
 */
export const plan = z
  .strictObject({
    workspace,
    agent: z.string().min(1).optional(),
    options: z.record(z.string(), z.string()).optional(),
    text: z.string(),
    references: references.optional(),
    // the session of a voice call, which is told to speak and not to write: in which language, and the call before it. The sessions it may reach are its `references`
    call: z.strictObject({ language: z.string().regex(/^[a-z]{2}$/), before: z.string().min(1).max(100).optional() }).optional(),
    branch: branch.optional(),
    worktree: z.strictObject({ name: z.string().max(1000).optional(), startFrom: z.enum(['remote', 'local']).optional() }).optional(),
  })
  .refine((p) => p.text !== '' || p.call !== undefined) // a call starts with nobody's words
  .refine((p) => (p.workspace.kind !== newProjectKind && p.workspace.kind !== scratchKind) || (p.branch === undefined && p.worktree === undefined)); // a new project has no commits, and a scratch folder no git

/** A plan as the client sent it. */
export type PlanRequest = z.infer<typeof plan>;
/** A plan as the host runs and stores it: the agent is always named (`openPlan` takes the host's own when the client named none). */
export type Plan = PlanRequest & { agent: string; /** Where the person sent it from, kept for a retry; none for this machine. */ device?: ConnectedDevice };

/**
 * What a fork is made from (ADR 0082), kept on its session until its agent is open. `snapshot` is null for a fork with the conversation alone, in the source's folder;
 * else `base` is the source's folder in its repository, `from` the branch the source's own worktree was cut from (none for a source in the person's checkout)
 * and `leftOut` the files the snapshot does not have. The host builds it: no client sends one.
 */
export type ForkPlan = { fork: { snapshot: string | null; base: string; from?: string; leftOut: string[] } };

export type Step = 'clone' | 'fetch' | 'project' | 'worktree' | 'checkout' | 'restore' | 'action' | 'agent' | 'message';
/** The moments a project's actions run at (ADR 0039). */
export type ActionWhen = 'afterClone' | 'newWorktree';
/** One transition of a step of a session's preparation. `detail` is the reason in words, never git's raw stderr, and `code` and `params` say it for a front-end. An `action` step names its action (`action`, cut) and the moment it runs at (`when`): each action is a step of its own. */
export type StepEvent = { kind: 'step'; step: Step; status: 'running' | 'done' | 'failed'; detail?: string; /** The code and parameters of `detail`; a step stored before they existed has neither. */ code?: string; params?: TextParams; action?: string; when?: ActionWhen };
