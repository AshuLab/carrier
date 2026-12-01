import { expect, test } from 'vitest';
import { chatConfigPathOf, chatPlacesOf, engineConfigPathOf, enginePlacesOf, projectsFolderOf, projectsPathOf, providersPathOf } from './places.ts';

test('the top of the folder holds only the files a person edits', () => {
  expect([engineConfigPathOf('/h'), chatConfigPathOf('/h'), providersPathOf('/h'), projectsPathOf('/h')]).toEqual(['/h/engine.json', '/h/chat.json', '/h/providers.json', '/h/projects.json']);
});

test('the default projects folder is at the top of the folder, owned by neither process', () => {
  expect(projectsFolderOf('/h')).toBe('/h/projects');
});

test('every place of the engine is under <folder>/engine/, the socket and the database in its state folder', () => {
  expect(enginePlacesOf('/h')).toEqual({
    dir: '/h/engine',
    state: '/h/engine/state',
    socket: '/h/engine/state/control.sock',
    db: '/h/engine/state/carrier.db',
    logs: '/h/engine/logs',
    repos: '/h/engine/repos',
    reviews: '/h/engine/reviews',
    worktrees: '/h/engine/worktrees',
  });
});

test('every place of the chat is under <folder>/chat/, the socket in its state folder', () => {
  expect(chatPlacesOf('/h')).toEqual({
    dir: '/h/chat',
    state: '/h/chat/state',
    socket: '/h/chat/state/chat.sock',
    logs: '/h/chat/logs',
    worktrees: '/h/chat/worktrees',
    pending: '/h/chat/pending',
    sessions: '/h/chat/sessions',
  });
});
