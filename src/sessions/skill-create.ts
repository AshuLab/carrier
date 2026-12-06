import { lstatSync, mkdirSync, mkdtempSync, renameSync, rmSync, symlinkSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { createScopedLogger } from '@ashulab/universal-logger';
import { isObject, readObject, refuse } from '../config/engine-edit.ts';
import { providersProblem, readProvidersFile } from '../config/providers.ts';

const log = createScopedLogger('skill-create');

/** What `createSkill` answers: the skill's folder in the skill home and each link on its own. `error` of a link that was not made is the code of the failure (`EACCES`, `EROFS`, ...), never a sentence. */
export type SkillCreatedReply = {
  name: string;
  path: string;
  links: ({ harness: 'claude' | 'agy'; path: string; linked: true } | { harness: 'claude' | 'agy'; path: string; linked: false; error: string })[];
};

/** The name of a skill made here (ADR 0066): a letter or a digit first, then letters, digits, `_`, `.` or `-`, at most 64. It lets no `/`, no leading `.` (so no `..`) and no `:` through, and no `$` that would match before a final newline: JavaScript's matches only at the very end. */
export const createdSkillName = /^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$/;

/** The code of a failure of the file system; a sentence is never carried, so a reply cannot echo a path or a message the machine wrote. */
const codeOf = (error: unknown) => ((error as NodeJS.ErrnoException).code ?? 'UNKNOWN');

/** Whether anything is at `path`, a link that points nowhere included (`stat` would follow it and say no); a parent that is not a folder holds nothing. */
function taken(path: string): boolean {
  try {
    lstatSync(path);
    return true;
  } catch (error) {
    const code = codeOf(error);
    if (code === 'ENOENT' || code === 'ENOTDIR') return false;
    throw error;
  }
}

/** Every `provider` the roles of `engine.json` name: the roles, the extra reviewers and the failover steps of each. */
function providersOfRoles(value: unknown): string[] {
  if (Array.isArray(value)) return value.flatMap(providersOfRoles);
  if (isObject(value) === false) return [];
  return Object.entries(value).flatMap(([key, entry]) => (key === 'provider' && typeof entry === 'string' ? [entry] : providersOfRoles(entry)));
}

/**
 * Makes the skill `name` in the skill home (`<home>/.agents/skills/<name>/SKILL.md`, written in a temporary folder renamed into place) and links it into the skills folder of every Claude Code account
 * (each `configDir` of `providers.json` and `~/.claude`) and into `~/.gemini/skills` when a role uses Antigravity; Codex reads the skill home, so it gets none (ADR 0066).
 * The name and the text are checked first and a place that is taken, a dangling link included, is refused naming it: nothing is written then and nothing is ever overwritten.
 * A link that cannot be made does not undo the skill nor the other links: the reply has each one's result.
 */
export function createSkill(skill: { name: string; description: string; instructions: string }, home: string, engineFile: string, folder: string): SkillCreatedReply {
  const { name } = skill;
  const description = skill.description.trim();
  const instructions = skill.instructions.trim();
  if (createdSkillName.test(name) === false) throw refuse('name', 'invalidName', `${JSON.stringify(name)} is not a valid skill name: use 1 to 64 letters, digits, "_", "." or "-", starting with a letter or a digit.`);
  if (description === '' || /[\r\n]/.test(description)) throw refuse('description', 'invalid', 'The description is one line of text.');
  if (instructions === '') throw refuse('instructions', 'empty', 'The instructions are empty.');

  const roles = readObject(engineFile);
  const read = readProvidersFile(folder);
  if (read.ok === false) throw refuse('(providers.json)', 'invalid', providersProblem(folder, read.errors));
  const accounts = Object.values(read.providers);
  const claudeFolders = new Set([join(home, '.claude'), ...accounts.flatMap((account) => (account.harness === 'claude' ? [account.configDir ?? join(home, '.claude')] : []))]);
  const usesAgy = [roles.agents, roles.failover].flatMap(providersOfRoles).some((provider) => Object.hasOwn(read.providers, provider) && read.providers[provider]!.harness === 'agy');
  const targets: { harness: 'claude' | 'agy'; path: string }[] = [
    ...[...claudeFolders].map((dir) => ({ harness: 'claude' as const, path: join(dir, 'skills', name) })),
    ...(usesAgy ? [{ harness: 'agy' as const, path: join(home, '.gemini', 'skills', name) }] : []),
  ];

  const skillHome = join(home, '.agents', 'skills');
  const path = join(skillHome, name);
  for (const place of [path, ...targets.map((target) => target.path)]) {
    if (taken(place)) throw refuse(place, 'exists', `There is already something at ${place}, so the skill was not created and nothing was written.`);
  }

  let temporary: string | undefined;
  try {
    mkdirSync(skillHome, { recursive: true });
    temporary = mkdtempSync(join(skillHome, `.${name}-`));
    writeFileSync(join(temporary, 'SKILL.md'), `---\nname: ${name}\ndescription: ${JSON.stringify(description)}\n---\n\n${instructions}\n`);
    renameSync(temporary, path);
  } catch (error) {
    if (temporary !== undefined) rmSync(temporary, { recursive: true, force: true });
    log.error('could not write a skill', error);
    throw refuse(path, 'notWritten', `The skill could not be written at ${path} (${codeOf(error)}), so nothing was created.`);
  }

  const links = targets.map((target): SkillCreatedReply['links'][number] => {
    try {
      mkdirSync(join(target.path, '..'), { recursive: true });
      symlinkSync(path, target.path);
      return { ...target, linked: true };
    } catch (error) {
      log.warn('could not link a skill', { link: target.path, error: codeOf(error) });
      return { ...target, linked: false, error: codeOf(error) };
    }
  });
  return { name, path, links };
}
