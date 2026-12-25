import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { expect, test } from 'vitest';

const files = readdirSync(import.meta.dirname, { recursive: true, encoding: 'utf8' }).filter((path) => /(?<!\.generated)\.tsx?$/.test(path));
const textOf = (path: string) => readFileSync(join(import.meta.dirname, path), 'utf8');

test('no file has more than 400 lines', () => {
  expect(files.filter((path) => textOf(path).split('\n').length > 401)).toEqual([]);
});

test('core knows nothing of the screens, of React or of the browser', () => {
  const wrong = files.filter((path) => path.startsWith('core/') && /from '(react|[^']*\/features\/[^']*|[^']*\/connection\/browser\.ts)'|\b(window|document|localStorage)\./.test(textOf(path)));
  expect(wrong).toEqual([]);
});
