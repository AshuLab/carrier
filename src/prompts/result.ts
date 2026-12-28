import type { AgentTask } from '../execution/agent-runner.ts';
import type { CallerResult, TriageResult } from '../execution/caller-result.ts';

const json = (result: CallerResult | TriageResult) => '```json\n' + JSON.stringify(result, null, 2) + '\n```';

/** The contract: where to write the result and which JSON shapes Carrier accepts for this stage. */
export function resultContract(task: AgentTask, pr: { number: number; headSha: string }): string[] {
  const { executionId, repo, epic, stage, resultPath } = task;
  const leading = stage === 'lead';
  const reviewing = stage === 'review' || leading;
  const common = { executionId, repo, epic, stage, summary: '<one or two sentences for the next agent of this epic: what you did and concluded>' };

  const written = `Before finishing, write exactly one JSON object to ${resultPath}. That path is also in the environment variable CARRIER_RESULT_PATH: write to "$CARRIER_RESULT_PATH" instead of retyping it, because a path with one segment missing is a result nobody reads. Repeat executionId, repo, epic and stage as given. Allowed outputs:`;
  const options = [{ title: '<a choice the person can pick>', detail: '<what picking it means>' }, { title: '<another choice>' }];
  const offering = '"options" is optional: when the question has two to four clear answers, list them, each with a short title; leave the field out otherwise.';
  if (stage === 'triage' || stage === 'refine') {
    const triaged: TriageResult[] = [
      { ...common, stage, outcome: 'completed' },
      { ...common, stage, outcome: 'needs_human', reason: `<why you could not ${stage} the issue>`, options },
    ];
    return [written, ...triaged.map(json), ...(stage === 'triage' ? ['Any route is a completed triage, the one that leaves the decision to a person included.', 'A completed triage that leaves the decision to a person can carry "options" too.'] : []), offering];
  }

  const completed = (evidence: string): CallerResult => ({
    ...common,
    stage,
    outcome: 'completed',
    pr,
    verification: { ci: 'passed', evidence },
    ...(reviewing && { observations: [{ id: '<stable-id>', title: '<non-blocking finding>', url: `https://github.com/${repo}/pull/${pr.number}#discussion_r456` }] }),
    ...(leading && { approval: { submitted: true, url: `https://github.com/${repo}/pull/${pr.number}#pullrequestreview-789` } }),
  });
  const changesRequested: CallerResult = {
    ...common,
    stage: leading ? 'lead' : 'review',
    outcome: 'changes_requested',
    pr,
    blockers: [{ id: '<stable-id>', title: '<blocker>', url: `https://github.com/${repo}/pull/${pr.number}#discussion_r123` }],
    resolved: ['<id of an earlier blocker that is now fixed>'],
  };
  const needsHuman: CallerResult = { ...common, stage, outcome: 'needs_human', reason: '<why a person has to step in>', options };
  const examples = reviewing
    ? [completed('<one line: which verifications you confirmed on this commit>'), changesRequested, needsHuman]
    : [completed('<one line: which verifications you ran and their result>'), needsHuman];

  return [
    written,
    ...examples.map(json),
    ...(reviewing ? [] : ['Replace pr.number and pr.headSha with the real final PR and its current head (take the head from gh pr view --json headRefOid). A failing CI is not a completed result.']),
    'verification.ci is "absent" when the repo has no CI; say so in evidence.',
    offering,
  ];
}
