import { homedir } from 'node:os';
import { editSkills } from '../config/role-edit.ts';
import { carrierHome, engineConfigPathOf } from '../config/places.ts';
import { createSkill } from '../control/skill-create.ts';
import { skillListOf } from '../control/skill-list.ts';
import { createSkills, type Skills } from '../harnesses/skills.ts';
import { withEngineOutcome } from './engine-reload.ts';
import type { ChatControls } from './server.ts';

/**
 * The requests about skills (ADR 0067): a role's own skills in `engine.json`, the list of what its harness finds and a skill made in the skill home.
 * The chat host answers them on its socket and `carrier config` runs them when no host does; `skills` keeps each list for the minute it keeps it, so the host makes one for its life.
 */
export const skillRequests = (folder = carrierHome(), skills: Skills = createSkills(), home = homedir()): Pick<ChatControls, 'editSkills' | 'listSkills' | 'createSkill'> => ({
  editSkills: ({ role, skills: changes }) => withEngineOutcome(editSkills(role, changes, engineConfigPathOf(folder), folder), folder),
  listSkills: ({ role, fresh }) => skillListOf(role, fresh === true, engineConfigPathOf(folder), folder, skills),
  createSkill: async (skill) => createSkill(skill, home, engineConfigPathOf(folder), folder),
});
