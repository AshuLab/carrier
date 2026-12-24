import { isPreparation } from '../orchestration/github.ts';
import type { AgentTask } from '../execution/agent-runner.ts';
import { slotOf } from '../storage/executions.ts';
import { personaLines } from './persona.ts';

/** Who the agent is, the ground rules, and what happened in earlier turns of this epic. */
export function intro(task: AgentTask, forgeAgent?: string): string[] {
  const { executionId, repo, epic, stage, context } = task;
  const slot = slotOf(task);
  const role = slot === null ? 'author' : slot === 'lead' ? 'lead reviewer' : slot === 'reviewer' ? 'reviewer' : `reviewer ${task.reviewerName ?? slot}`; // an extra reviewer is called by its name
  const lines = [
    isPreparation(stage)
      ? `You ${stage} issue #${epic} in ${repo}, before anyone builds it. Execution ${executionId}, stage ${stage}.`
      : `You are the ${role} of the final integration PR of epic #${epic} in ${repo}. Execution ${executionId}, stage ${stage}.`,
    ...personaLines(task),
    'Nobody answers questions during this run: decide, and use needs_human when you cannot.',
    'Apply the repo\'s own rules (its docs, agent instructions and conventions) to choose and evaluate tests, CI and blockers. Do not assume commands from other repos.',
  ];
  if (forgeAgent) {
    lines.push(`Your GitHub token expires about an hour after this run starts. If a \`gh\` call fails with 401 (Bad credentials), run it again as \`agent-forge gh ${forgeAgent} <the same arguments>\` from inside the workspace. git renews its own credentials.`);
  }
  if (context.verifyStateFirst) {
    lines.push(isPreparation(stage)
      ? `This stage already ran on this issue. Before acting, verify what it left (comments, labels, branches, sub-issues) and the replies since, and go on from there: what it left is yours to finish, never to publish twice, and an epic branch or a sub-issue of its own is no reason to stop for a person. Its route labels may be gone: leave the route again${stage === 'triage' ? ', in a new comment and as a label' : ''}.`
      : 'A previous attempt of this stage was interrupted. Before acting, verify what is already done (branch, commits, PR, comments, threads) and continue from there instead of repeating work.');
  }
  if (context.previousSummaries.length > 0) {
    lines.push('Summaries of the previous turns, oldest first:', ...context.previousSummaries.map((s, i) => `${i + 1}. ${s}`));
  }
  return lines;
}
