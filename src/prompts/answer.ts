import type { AgentTask } from '../execution/agent-runner.ts';

/** What a person said when they resumed the epic (ADR 0116): nothing without an answer. */
export function answer({ stage, context }: AgentTask): string[] {
  const given = context.answer;
  if (!given) return [];
  return [
    'A person answered the stop of this epic from Carrier. What follows is their own answer, given here and not on the issue or the pull request: take it as their decision.',
    ...(given.option === undefined ? [] : [`The option they chose: ${given.option}`]),
    ...(given.text === undefined ? [] : ['Their words:', ...given.text.split('\n').map((line) => `> ${line}`)]),
    ...(given.files.length > 0 ? ['The files they attached (copies on this machine):', ...given.files.map((file) => `- ${file}`)] : []),
    ...(stage === 'triage' ? ['This is the decision that was left to a person: do not leave the same question to them again. Write your route label again.'] : []),
    ...(stage === 'refine' ? ['This settles what you stopped for: do not wait for a reply on the issue, and put the ready label again when the work is ready.'] : []),
  ];
}
