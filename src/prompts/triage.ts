import type { AgentTask } from '../execution/agent-runner.ts';
import { defaultSkills } from '../config/skills.ts';
import { invoke, skillsOf } from './invoke.ts';
import { trustedComments } from './triage-comment.ts';

/** Stage `triage`: decide who can prepare the issue and leave the route as its labels, which is what the engine reads (ADR 0113). */
export const triage = (task: AgentTask): string[] => [
  `Invoke ${invoke(task, (skillsOf(task).triage ?? defaultSkills.triage).name)} for issue #${task.epic}. Follow it to its end, the preparation of a contained issue included.`,
  `Carrier decides what comes next only by the labels you leave on issue #${task.epic}: check that they are there before you finish.`,
  ...preparing(task),
];

/** Stage `refine`: take the issue to an epic with its tickets. One run for the three skills, because the brief and the spec are uncommitted files until the last one pushes them. */
export const refine = (task: AgentTask): string[] => {
  const { sharpen, spec, tickets } = skillsOf(task).refine ?? defaultSkills.refine;
  return [
    `Triage routed issue #${task.epic} to be refined. Invoke ${invoke(task, sharpen.name)} for issue #${task.epic}, then ${invoke(task, spec.name)} on the brief it leaves, then ${invoke(task, tickets.name)} on that spec, in this order and in this same run.`,
    'A reply that counts to a comment "Stopped in ..." settles the call it asked for: take it as decided and go on.',
    'If one of them stops for a person, stop there: do not invoke the next one, and use needs_human with its question.',
    `Carrier goes on to build the epic only when the ready label is on issue #${task.epic}, which the last skill puts: check that it is there before you finish, and never put it on work that is not ready.`,
    ...preparing(task),
  ];
};

const preparing = (task: AgentTask) => [
  ...trustedComments(task.epic),
  `Issue #${task.epic} itself becomes the epic: update it, never open another issue in its place. Write no code and open no pull request.`,
  'Do not end your turn while a subagent or a background task of yours is still running: wait for it in the foreground. The run ends with your turn, and anything still running is stopped with it.',
];
