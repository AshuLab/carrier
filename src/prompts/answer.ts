import type { AgentTask } from '../execution/agent-runner.ts';

type Given = NonNullable<AgentTask['context']['answer']>;
type Decision = NonNullable<AgentTask['context']['decisions']>[number];

const words = (given: Given): string[] => [
  ...(given.option === undefined ? [] : [`The option they chose: ${given.option}`]),
  ...(given.text === undefined ? [] : ['Their words:', ...given.text.split('\n').map((line) => `> ${line}`)]),
  ...(given.files.length > 0 ? ['The files they attached (copies on this machine):', ...given.files.map((file) => `- ${file}`)] : []),
];

// The same decision reads differently to who has to make the changes and to who asked for them.
function decided(author: boolean, { side, of, blockers, ...given }: Decision): string[] {
  const reviewer = of === 'lead' ? 'the lead reviewer' : 'the reviewer';
  const verdict = {
    reviewer: author
      ? `They sided with ${reviewer}: make the changes it asked for on these points.`
      : `They sided with ${reviewer}: the author has to make these changes. Check that they were made, and ask nothing else about these points.`,
    author: author
      ? 'They sided with you, the author: do not make the changes asked for on these points, even if a review asks for them again.'
      : 'They sided with the author: do not ask for these changes again, as a blocker or as an observation.',
    more: given.text !== undefined || given.files.length > 0
      ? author
        ? 'They granted more reviews and said what they want, below: follow it on these points, even if a review asks for something else.'
        : 'They granted more reviews and said what they want, below: check that it was followed on these points, and ask for nothing that goes against it.'
      : author
        ? 'They picked no side and granted more reviews: keep answering what is still open.'
        : 'They picked no side and granted more reviews: keep reviewing what is still open.',
  }[side];
  return [
    `A person decided a disagreement between the author and ${reviewer} from Carrier. Their decision holds for the rest of this work.`,
    ...(blockers.length > 0 ? ['What was in dispute:', ...blockers.map((title) => `- ${title}`)] : []),
    verdict,
    ...words(given),
  ];
}

const inside = 'What they said is between them and you. Do not quote it, and do not mention that a person answered or decided, in an issue, a pull request, a comment or a commit: the code and the docs say what was settled, in your own words.';

/** What a person said when they resumed the epic, and the disagreements they decided (ADR 0116): nothing without either. */
export function answer({ stage, context }: AgentTask): string[] {
  const decisions = (context.decisions ?? []).flatMap((decision) => decided(stage === 'fix', decision));
  const given = context.answer;
  if (!given) return decisions.length > 0 ? [...decisions, inside] : [];
  return [
    'A person answered the stop of this epic from Carrier. What follows is their own answer, given here and not on the issue or the pull request: take it as their decision.',
    ...words(given),
    ...(stage === 'triage' ? ['This is the decision that was left to a person: do not leave the same question to them again. Write your route label again.'] : []),
    ...(stage === 'refine' ? ['This settles what you stopped for: do not wait for a reply on the issue, and put the ready label again when the work is ready.'] : []),
    ...decisions,
    inside,
  ];
}
