import type { FleetConfig, RoleName } from './roles.ts';

// The skill each stage of a role runs, for the roles of everywhere. The rule is the engine's (`src/config/skills.ts`).

export type SkillStage = 'ship' | 'fix' | 'review' | 'publish';
/** `name` is null for a publish stage that is off: the review skill publishes by itself. */
export type StageSkill = { stage: SkillStage; name: string | null; origin: 'solve' | 'global' | 'role' };
type Level = { review?: string; publish?: string | null };

const solve: Record<SkillStage, string> = { ship: 'ship', fix: 'code-resolve', review: 'code-review', publish: 'code-post' };

export function roleSkills({ agents, skills }: FleetConfig, key: RoleName | string, isExtra: boolean): StageSkill[] {
  /** The strongest level first; one that is `written` is the person's even when it says what Solve's is. */
  const pick = (stage: SkillStage, levels: { name: string | null | undefined; origin: StageSkill['origin']; written: boolean }[]): StageSkill => {
    const found = levels.find(({ name }) => name !== undefined);
    if (found === undefined) return { stage, name: solve[stage], origin: 'solve' };
    return { stage, name: found.name!, origin: found.written || found.name !== solve[stage] ? found.origin : 'solve' };
  };
  if (key === 'author' && isExtra === false) {
    return (['ship', 'fix'] as const).map((stage) => pick(stage, [{ name: agents.author.skills?.[stage], origin: 'role', written: true }, { name: skills[stage], origin: 'global', written: false }]));
  }
  const isLead = key === 'leadReviewer' && isExtra === false;
  const own: Level | undefined = isExtra ? agents.extraReviewers?.[key]?.skills?.review : isLead ? agents.leadReviewer?.skills?.lead : agents.reviewer.skills?.review;
  return (['review', 'publish'] as const).map((stage) => pick(stage, [
    { name: own?.[stage], origin: 'role', written: true },
    ...(isLead ? [{ name: (skills.lead as Level)[stage], origin: 'global' as const, written: true }] : []),
    { name: skills.review[stage], origin: 'global', written: false },
  ]));
}

type SkillList = { skills: { name: string; on: boolean }[]; approximate: boolean };
/** Whether the account's list has a skill. A name with no plugin is the one of any plugin, as the engine reads it. */
export function skillAnswer({ skills, approximate }: SkillList, { name, origin }: { name: string } & Pick<StageSkill, 'origin'>): 'found' | 'off' | 'approximate' | 'missing' | 'missingDefault' {
  const held = skills.filter((one) => (name.includes(':') ? one.name : one.name.slice(one.name.indexOf(':') + 1)) === name);
  if (held.length > 0) return held.some(({ on }) => on) ? 'found' : 'off';
  return approximate ? 'approximate' : origin === 'solve' ? 'missingDefault' : 'missing';
}
export const skillInvocation = (name: string, harness: string | undefined) => (harness === 'codex' ? '$' : '/') + name;

/** Why a new skill cannot be called so. */
export function skillNameProblem(name: string, taken: string[]): 'badStart' | 'badCharacters' | 'tooLong' | 'taken' | undefined {
  if (/^[a-z\d]/i.test(name) === false) return 'badStart';
  if (/^[\w.-]+$/.test(name) === false) return 'badCharacters';
  if (name.length > 64) return 'tooLong';
  return taken.some((one) => one.toLowerCase() === name.toLowerCase()) ? 'taken' : undefined;
}
