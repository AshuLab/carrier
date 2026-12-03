import type { HarnessName } from './names.ts';
import type { SkillAnswer, SkillList, Skills } from './skills.ts';

/** The skills port for tests: answers `present` unless told otherwise, and records what it was asked. */
export class FakeSkills implements Skills {
  /** What `has` answers, by skill name; a name not listed is `present`. */
  answers: Record<string, SkillAnswer> = {};
  asked: { harness: HarnessName; configDir: string | undefined; name: string }[] = [];
  /** What `list` answers. */
  listed: SkillList = { skills: [], approximate: false, at: 0 };
  listAsked: { harness: HarnessName; configDir: string | undefined; fresh: boolean | undefined }[] = [];
  async list(harness: HarnessName, configDir: string | undefined, options?: { fresh?: boolean }) {
    this.listAsked.push({ harness, configDir, fresh: options?.fresh });
    return this.listed;
  }
  async has(harness: HarnessName, configDir: string | undefined, name: string) {
    this.asked.push({ harness, configDir, name });
    return this.answers[name] ?? 'present';
  }
}
