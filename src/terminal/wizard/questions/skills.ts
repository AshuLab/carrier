import { skillsWithoutOwn, storedSkill, type SkillStage, type Target } from '../../../config/role-edit.ts';
import { skillNameProblem, type Config } from '../../../config/schema.ts';
import { typedSkill } from '../../../config/skills.ts';
import type { Ui } from '../../prompts/types.ts';
import type { RoleSkills } from '../build-config.ts';

/** Why a typed skill cannot be written for a stage, or undefined: the config's rule for the name once a leading `/` or `$` is dropped, and `none` only for a publish skill. An empty value is fine, it puts the stage back to what the role takes. */
export function skillRefusal(stage: SkillStage, value: string): string | undefined {
  const name = typedSkill(value);
  if (name === '' || (stage === 'publish' && name === 'none')) return undefined;
  if (name === 'none') return `only a publish skill can be none, ${stage} has to name a skill`;
  return skillNameProblem(name);
}

/** One role of the run and what is known of its skills: where its entry sits in the file, the stages it runs, what the file names now, and what the flags answered (each as typed). */
export type SkillSubject = {
  /** How a prompt calls the role; an extra reviewer is never called by its name, because the journal knows a question by its words. */
  label: string;
  target: Target;
  stages: readonly SkillStage[];
  start?: RoleSkills;
  flags: Partial<Record<SkillStage, string>>;
  /** An extra reviewer that is not in the file starts on what the Reviewer ended with ("same as the Reviewer"). */
  likeReviewer?: boolean;
};

/** A lone `-` is how a person puts a stage back to what the role takes without its own entry: Enter keeps the answer shown, so an empty one cannot say it. */
const typedAnswer = (answer: string) => (answer.trim() === '-' ? '' : answer);

/** What a stage says in a prompt: `none` for a publish skill that is `null`. */
const shown = (name: string | null | undefined) => (name === null ? 'none' : (name ?? ''));

const explanation = [
  "Carrier runs Solve's skills: ship, code-review with code-post, and code-resolve.",
  'Each stage can run a skill of yours instead, and every role can have its own:',
  '  ship (author)',
  "    does: builds the epic's slices and leaves one final pull request open for you to test.",
  '    leaves: that pull request closing the epic, and the work in its own linked git worktree.',
  '  review (reviewer, extra reviewers, lead reviewer)',
  "    does: judges the final pull request against the epic's spec and tickets.",
  '    leaves: its blockers and observations, each with an id that stays the same while the finding does.',
  '  publish (same roles)',
  "    does: posts the review's findings on the pull request; none means review publishes by itself.",
  '    leaves: the findings posted on the pull request.',
  '  fix (author)',
  '    does: answers the findings of the last review and fixes what applies.',
  '    leaves: an answer to each finding, its changes pushed, and the threads open for the reviewer.',
  'A skill of yours has to be installed globally for the account of the role that runs it; type its name, with plugin:skill for a plugin.',
  'The full contract of each stage is in docs/writing-a-skill.md.',
].join('\n');

/**
 * The skills each role names, as its own entry holds them (`storedSkill`, the rule `carrier config` writes through): nothing for a stage that is what the role takes without its own.
 * Flags answer their stages and nothing is asked, whatever else the file names stays; with none, one question asks "use Solve's skills for every role?" (Enter yes, writing none; it starts on no while the file names skills) and a no asks each stage of each role, starting on the name it has now.
 * A run that cannot ask keeps what the file names.
 */
export async function askSkills(ui: Ui, subjects: SkillSubject[], global: Config['skills'], interactive: boolean): Promise<(RoleSkills | undefined)[]> {
  const withoutOwn = (subject: SkillSubject) => skillsWithoutOwn(subject.target, global);
  const stored = (subject: SkillSubject, stage: SkillStage, typed: string) => storedSkill(stage, typed, withoutOwn(subject)[stage]);
  const compact = (skills: RoleSkills) => (Object.keys(skills).length > 0 ? skills : undefined);

  if (subjects.some((subject) => Object.keys(subject.flags).length > 0) || !interactive) {
    return subjects.map((subject) => {
      const skills: RoleSkills = { ...subject.start };
      for (const stage of subject.stages) {
        const typed = subject.flags[stage];
        if (typed === undefined) continue;
        const value = stored(subject, stage, typed);
        if (value === undefined) delete skills[stage];
        else skills[stage] = value;
      }
      return compact(skills);
    });
  }

  ui.note(explanation, 'Skills');
  if (await ui.confirm("Use Solve's skills for every role?", !subjects.some((subject) => subject.start !== undefined))) return subjects.map(() => undefined);

  const answers: (RoleSkills | undefined)[] = [];
  let reviewer: Partial<Record<SkillStage, string | null>> = {}; // what the Reviewer runs after its answers
  for (const subject of subjects) {
    const skills: RoleSkills = {};
    const now: Partial<Record<SkillStage, string | null>> = {};
    for (const stage of subject.stages) {
      const without = withoutOwn(subject)[stage];
      const own = subject.start?.[stage];
      const sameAsReviewer = subject.likeReviewer && subject.start === undefined && reviewer[stage] !== undefined;
      const current = own !== undefined ? own : sameAsReviewer ? reviewer[stage] : without;
      let value: string | null | undefined;
      for (;;) {
        const answer = await ui.text({
          message: `${subject.label} ${stage} skill`,
          placeholder: `Enter keeps it, - puts it back to what the role takes${stage === 'publish' ? '; none: the review skill publishes by itself' : ''}`,
          defaultValue: shown(current),
          validate: (typed) => skillRefusal(stage, typedAnswer(typed)),
        });
        const refusal = skillRefusal(stage, typedAnswer(answer));
        if (refusal === undefined) {
          value = stored(subject, stage, typedAnswer(answer));
          now[stage] = value === undefined ? without : value;
          break;
        }
        ui.warn(`${refusal}: try another name`);
      }
      if (value !== undefined) skills[stage] = value;
    }
    if (subject.target === 'reviewer') reviewer = now;
    answers.push(compact(skills));
  }
  return answers;
}
