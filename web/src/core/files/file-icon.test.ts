import { expect, test } from 'vitest';
import material from '../../../../apple/Sources/CarrierCore/Resources/FileIcons/icons.json' with { type: 'json' };
import { fileIconName } from './file-icon.ts';

const table = { fileExtensions: { ts: 'typescript', 'test.ts': 'test' }, fileNames: { 'readme.md': 'readme', '.github/dependabot.yml': 'dependabot' }, folderNames: { src: 'folder-src' }, folder: 'folder' };

test('a file has the icon of its name, then of its longest extension', () => {
  const icons = ['a.ts', 'web/a.TEST.ts', 'docs/README.md', '.github/dependabot.yml', 'dependabot.yml', 'constructor', 'a.constructor', 'src/', 'other/', ''].map((path) => fileIconName(path, table));
  expect(icons).toEqual(['typescript', 'test', 'readme', 'dependabot', undefined, undefined, undefined, 'folder-src', 'folder', undefined]);
});

test('a real set has the common ones', () => {
  for (const path of ['a.ts', 'a.swift', 'package.json', 'Dockerfile', '.gitignore', 'src/']) expect(fileIconName(path, material)).toBeTypeOf('string');
});
