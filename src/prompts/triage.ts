import type { AgentTask } from '../execution/agent-runner.ts';
import { invoke, skillsOf } from './invoke.ts';
import { defaultSkills } from '../config/skills.ts';

/** Stage `triage`: decide who can prepare the issue and leave the route as its labels, which is what the engine reads (ADR 0113). */
export const triage = (task: AgentTask): string[] => [
  `Invoke ${invoke(task, (skillsOf(task).triage ?? defaultSkills.triage!).name)} for issue #${task.epic}. Follow it to its end, the preparation of a contained issue included.`,
  `Carrier decides what comes next only by the labels you leave on issue #${task.epic}: check that they are there before you finish.`,
  `Issue #${task.epic} itself becomes the epic: update it, never open another issue in its place. Write no code and open no pull request.`,
  'Do not end your turn while a subagent or a background task of yours is still running: wait for it in the foreground. The run ends with your turn, and anything still running is stopped with it.',
];
