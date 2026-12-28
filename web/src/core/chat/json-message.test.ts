import { expect, test } from 'vitest';
import { jsonMessage } from './json-message.ts';

test('a report of a slice is told from any other object, and both from text', () => {
  const report = { slice: 285, outcome: 'ready-to-merge', branch: 'a/b', pr: 'https://github.com/o/r/pull/289', definitionOfDone: { tests: true, docs: false }, note: 'n' };
  expect(jsonMessage(`\`\`\`json\n${JSON.stringify(report)}\n\`\`\``)).toEqual({ is: 'slice', slice: 285, outcome: 'Ready to merge', tone: 'good', pull: { url: report.pr, number: '289' }, branch: 'a/b', checks: [{ name: 'docs', passed: false }, { name: 'tests', passed: true }], note: 'n' });
  expect(jsonMessage(JSON.stringify({ ...report, extra: 1 }))?.is).toBe('fields');
  for (const text of ['hello', '{ not json', '{}', '[1]', 'See {"a":1}']) expect(jsonMessage(text), text).toBeUndefined();
});

test('each value of an object is drawn as what it is', () => {
  const fields = jsonMessage(JSON.stringify({ prUrl: 'https://github.com/o/r', isDone: true, count: 0, path: 'src/a.ts', words: 'a b', list: ['x', 2], none: null, nested: { a: { b: 1 } }, link: 'javascript:alert(1)' }));
  expect(fields).toEqual({ is: 'fields', fields: [
    { label: 'Pr url', value: { is: 'link', url: 'https://github.com/o/r', text: 'o/r' } }, { label: 'Is done', value: { is: 'flag', on: true } }, { label: 'Count', value: { is: 'number', text: '0' } },
    { label: 'Path', value: { is: 'code', text: 'src/a.ts' } }, { label: 'Words', value: { is: 'text', text: 'a b' } }, { label: 'List', value: { is: 'list', items: ['x', '2'] } },
    { label: 'Nested', value: { is: 'code', text: '{"a":{"b":1}}' } }, { label: 'Link', value: { is: 'text', text: 'javascript:alert(1)' } },
  ] });
});
