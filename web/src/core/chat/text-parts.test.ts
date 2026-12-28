import { expect, test } from 'vitest';
import { textParts } from './text-parts.ts';

test('what an agent folds is apart from its text, but not in a block of code nor before it ends', () => {
  expect(textParts('Hi\n<details>\n<summary>The <b>log</b></summary>\n\nline\n<details>\ninner\n</details>\n</details>\nBye')).toEqual([
    { is: 'text', text: 'Hi' }, { is: 'details', summary: 'The log', text: 'line\n<details>\ninner\n</details>', isOpen: false }, { is: 'text', text: 'Bye' },
  ]);
  expect(textParts('<details open><summary>One</summary>line</details>')).toEqual([{ is: 'details', summary: 'One', text: 'line', isOpen: true }]);
  for (const text of ['plain', '```html\n<details>\n</details>\n```', '<details>\n<summary>Still']) expect(textParts(text), text).toMatchObject([{ is: 'text' }]);
});
