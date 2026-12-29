import type { rolesNewHint } from '../../../../src/client/copy/copy.generated.ts';
import { skillNameProblem, type SkillStage } from './role-skills.ts';
import type { SkillText } from './skill-templates.ts';

export const SKILL_LIMITS = { name: 64, description: 1024, instructions: 12_000 };
type Hint = Parameters<typeof rolesNewHint>[1]['which'];

/** What Fleet expects of a skill's text for each stage. Only hints: a text can say it in other words. */
const expected: Record<SkillStage, Partial<Record<Hint, RegExp>>> = {
  ship: { shipCloses: /closes\s+#/i, shipWorktree: /worktree/i, shipReport: /head\s+commit/i },
  fix: { fixAnswer: /\b(thread|reply|replies|answer)/i, fixPush: /\bpush/i, fixMerge: /(never|not|n't)\s+merge/i },
  review: { reviewFindings: /\bblockers?\b/i, reviewIds: /\bids?\b/i, reviewUnverified: /(could\s+not|cannot|can't|unable\s+to)\s+(verify|conclude)/i },
  publish: { postPosts: /gh\s+pr|pull\s+request/i, postIds: /\bids?\b/i, postUnposted: /could\s+not|cannot|can't|unable\s+to/i },
};
export const skillHints = (stage: SkillStage, { description, instructions }: SkillText) =>
  (Object.entries(expected[stage]) as [Hint, RegExp][]).map(([which, pattern]) => ({ which, isMentioned: pattern.test(`${description}\n${instructions}`) }));

/** The file as the sessions service writes it (`src/sessions/skill-create.ts`). */
export const skillFile = ({ name, description, instructions }: SkillText) => `---\nname: ${name}\ndescription: ${JSON.stringify(description.trim())}\n---\n\n${instructions.trim()}\n`;

/** Whether the three can be written: the service refuses the rest. */
export const isSkillWhole = (text: SkillText, taken: string[]) =>
  skillNameProblem(text.name, taken) === undefined && text.description.trim() !== '' && text.description.length <= SKILL_LIMITS.description && text.instructions.trim() !== '' && text.instructions.length <= SKILL_LIMITS.instructions;
