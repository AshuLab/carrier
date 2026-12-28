import { expect, test } from 'vitest';
import type { AttachedFile } from '../../../../src/client/message/attachments.ts';
import { asideMessages, FilesGone, FilesNotKept, WrittenMeanwhile } from './aside.ts';
import { LONG_PASTE, messageParts, putPaste, withoutPastes } from './pasted.ts';
import { recall } from './recall.ts';

const file = (id: string): AttachedFile => ({ id, name: id, size: 1, sent: 1, copy: { id, path: `/x/sessions/pending/${id}/${id}` } });

function box(sent: string[], pages: string[][] = []) {
  let content = { text: '', files: [] as AttachedFile[] };
  const all = [...sent];
  const walk = recall({
    content: () => content,
    put: (next) => write(next),
    sent: () => all,
    readOlder: async () => {
      const page = pages.shift();
      all.push(...(page ?? []));
      return page !== undefined;
    },
  });
  const write = (next: typeof content) => {
    content = next;
    walk.follow();
  };
  return { walk, write, content: () => content };
}

test('the messages sent before are walked, and the end of the walk brings back what there was', async () => {
  const { walk, write, content } = box(['three', 'three', ' ', 'two'], [['zero'], ['one']]);
  write({ text: '', files: [file('mine')] });
  const texts = [];
  for (let step = 0; step < 5; step++) texts.push([await walk.older(), content().text]);
  expect(texts).toEqual([[true, 'three'], [true, 'two'], [true, 'zero'], [true, 'one'], [false, 'one']]);
  expect([walk.place(), walk.written()]).toEqual([{ back: 3, of: 4 }, { text: '', files: [file('mine')] }]);
  walk.newer();
  expect(content()).toEqual({ text: 'zero', files: [] });
  walk.cancel();
  expect([content(), walk.place()]).toEqual([{ text: '', files: [file('mine')] }, undefined]);
  await walk.older();
  walk.newer();
  expect(content().files).toHaveLength(1);
});

test('what is typed chooses which are walked, and changing the one that is shown makes it the message, with the files there were', async () => {
  const { walk, write, content } = box(['Fix the build\n\nAttached files:\n- /x/sessions/pending/a1/a.txt', 'other', 'fix it']);
  write({ text: 'FIX', files: [file('mine')] });
  await walk.older();
  expect(content()).toMatchObject({ text: 'Fix the build', files: [{ id: 'a1' }] });
  await walk.older();
  expect([content().text, await walk.older()]).toEqual(['fix it', false]);
  walk.newer();
  write({ ...content(), text: 'Fix the build now' });
  expect([walk.place(), content().text, content().files.map(({ id }) => id)]).toEqual([undefined, 'Fix the build now', ['a1', 'mine']]);
});

test('a long paste is a block on lines of its own, with a fence longer than any inside it; in code it is only text', () => {
  const long = `${'x'.repeat(LONG_PASTE)}\n\`\`\`\`\nend`;
  const { text, cursor } = putPaste('see this  please', { start: 9, end: 9 }, long);
  expect(messageParts(text)).toEqual([{ part: 'typed', text: 'see this' }, { part: 'pasted', text: long }, { part: 'typed', text: 'please' }]);
  expect(text.slice(cursor)).toBe(' please');
  expect(withoutPastes(text)).toBe('see this \n\n please');
  expect(putPaste('ab', { start: 1, end: 1 }, 'short')).toEqual({ text: 'ashortb', cursor: 6 });
  const code = '```ts\n\n```';
  expect(messageParts(putPaste(code, { start: 6, end: 6 }, 'y'.repeat(LONG_PASTE + 1)).text)).toMatchObject([{ part: 'code', language: 'ts' }]);
  const wider = putPaste(code, { start: 6, end: 6 }, 'a\n```\nb');
  expect([messageParts(wider.text), wider.text.slice(0, wider.cursor)]).toEqual([[{ part: 'code', language: 'ts', text: 'a\n```\nb' }], '````ts\na\n```\nb']);
  expect(messageParts('```\nnot closed')).toEqual([{ part: 'typed', text: '```\nnot closed' }]);
});

test('a message is put aside with its files and comes back; one whose file cannot be kept stays', async () => {
  const kept = new Map<string, unknown>();
  const memory = { getItem: (key: string) => (kept.get(key) as string) ?? null, setItem: (key: string, value: string) => void kept.set(key, value) };
  const files = { put: async (id: string, all: unknown) => void kept.set(id, all), take: async (id: string) => kept.get(id) as never, remove: async (id: string) => void kept.delete(id) };
  const aside = asideMessages(memory, files);
  const source = { name: 'a.txt', size: 1, read: async () => new Uint8Array(1) };
  const attached: unknown[] = [];
  const written = { text: 'hello', quote: 'before', references: [], files: [file('a')] };
  let now: object = written;
  let arrives = false;
  const target = { state: () => now as typeof written, files: { sources: () => [source], settle: async () => {}, attach: (all: unknown[]) => {
    attached.push(...all);
    now = { ...now, files: [arrives ? file('b') : { ...file('b'), copy: undefined }] };
  } }, replace: (content: object) => void (now = { files: [], ...content }) };

  await expect(aside.put({ ...target, files: { ...target.files, sources: () => [] } }, 'x')).rejects.toBeInstanceOf(FilesNotKept);
  expect(now).toBe(written);
  await aside.put(target, 'Fix');
  expect(now).toMatchObject({ text: '', files: [] });
  const [message] = asideMessages(memory, files).state().messages;
  expect(message).toMatchObject({ text: '> before\n\nhello', files: ['a.txt'.replace('.txt', '')], origin: 'Fix' });
  await aside.take(message!.id, target);
  expect([(now as { text: string }).text, aside.state().messages.length, kept.has(message!.id)]).toEqual(['> before\n\nhello', 1, true]); // the host does not have its file yet
  attached.length = 0;
  now = { text: '', references: [], files: [] };
  arrives = true;
  await Promise.all([aside.take(message!.id, target), aside.take(message!.id, target)]);
  expect([(now as { text: string }).text, attached, aside.state().messages, kept.has(message!.id)]).toEqual(['> before\n\nhello', [source], [], false]);

  now = written;
  const putting = aside.put(target, 'Fix');
  now = { ...written, text: 'hello again' };
  await expect(putting).rejects.toBeInstanceOf(WrittenMeanwhile);
  expect([now, aside.state().messages]).toEqual([{ ...written, text: 'hello again' }, []]);

  await aside.put(target, 'Fix');
  const { id } = aside.state().messages[0]!;
  kept.set(id, []);
  await expect(aside.take(id, target)).rejects.toBeInstanceOf(FilesGone);
  expect(aside.state().messages).toHaveLength(1);
});
