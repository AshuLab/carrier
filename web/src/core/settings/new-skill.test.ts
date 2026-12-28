import { readFileSync } from 'node:fs';
import { expect, test } from 'vitest';
import { isSkillWhole, skillFile, skillHints } from './new-skill.ts';
import { skillTemplates } from './skill-templates.ts';

const all = Object.entries(skillTemplates) as [keyof typeof skillTemplates, (typeof skillTemplates)['ship']][];

test('the templates are the ones of the guide, can be written as they are, and say all that Fleet expects', () => {
  const guide = readFileSync(new URL('../../../../docs/writing-a-skill.md', import.meta.url), 'utf8');
  for (const [stage, text] of all) {
    expect(guide).toContain(text.instructions);
    expect(guide).toContain(text.description);
    expect(isSkillWhole(text, [])).toBe(true);
    expect(skillHints(stage, text).filter(({ isMentioned }) => !isMentioned)).toEqual([]);
  }
});

test('a text that says nothing has no hint found, and the file quotes the description', () => {
  const text = { name: 'mine', description: 'Says "hi"', instructions: ' Do it. ' };
  expect(skillHints('ship', text).map(({ isMentioned }) => isMentioned)).toEqual([false, false, false]);
  expect(skillFile(text)).toBe('---\nname: mine\ndescription: "Says \\"hi\\""\n---\n\nDo it.\n');
  expect(isSkillWhole(text, ['Mine'])).toBe(false);
});
