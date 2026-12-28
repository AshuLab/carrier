import { homedir } from 'node:os';
import { editSkills } from '../config/role-edit.ts';
import { carrierHome, engineConfigPathOf } from '../config/places.ts';
import { createSkills, type Skills } from '../harnesses/skills.ts';
import { withEngineOutcome } from './engine-reload.ts';
import type { ChatControls } from './server.ts';
import { createSkill } from './skill-create.ts';
import { skillListOf } from './skill-list.ts';

/**
 * The requests about skills (ADR 0067): a role's own skills in `engine.json`, the list of what its harness finds and a skill made in the skill home.
 * The sessions service answers them on its socket and `carrier config` runs them when no host does; `skills` keeps each list for the minute it keeps it, so the host makes one for its life.
 * `written` is called once `engine.json` is written (`editSkills`): the sessions service tells the connections that subscribed to the engine config (ADR 0097) there, as `engineRequests` does.
 */
export const skillRequests = (folder = carrierHome(), skills: Skills = createSkills(), home = homedir(), written: () => void = () => {}) => ({
  editSkills: ({ role, skills: changes }) => {
    const saved = editSkills(role, changes, engineConfigPathOf(folder), folder);
    written();
    return withEngineOutcome(saved, folder);
  },
  listSkills: ({ role, fresh }) => skillListOf(role, fresh === true, engineConfigPathOf(folder), folder, skills),
  createSkill: async (skill) => createSkill(skill, home, engineConfigPathOf(folder), folder),
}) satisfies Pick<ChatControls, 'editSkills' | 'listSkills' | 'createSkill'>;
