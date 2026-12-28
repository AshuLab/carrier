import { expect, test } from 'vitest';
import { audioPlacesOf, carrierHome, sessionsConfigPathOf, sessionsPlacesOf, engineConfigPathOf, enginePlacesOf, projectsFolderOf, projectsPathOf, providersPathOf } from './places.ts';

test('the top of the folder holds only the files a person edits', () => {
  expect([engineConfigPathOf('/h'), sessionsConfigPathOf('/h'), providersPathOf('/h'), projectsPathOf('/h')]).toEqual(['/h/engine.json', '/h/sessions.json', '/h/providers.json', '/h/projects.json']);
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
    reviews: '/h/engine/reviews',
    worktrees: '/h/engine/worktrees',
  });
});

test('every place of the sessions service is under <folder>/sessions/, the socket in its state folder', () => {
  expect(sessionsPlacesOf('/h')).toEqual({
    dir: '/h/sessions',
    state: '/h/sessions/state',
    allowedHosts: '/h/sessions/state/allowed-hosts.json',
    socket: '/h/sessions/state/sessions.sock',
    logs: '/h/sessions/logs',
    worktrees: '/h/sessions/worktrees',
    scratch: '/h/sessions/scratch',
    calls: '/h/sessions/calls',
    pending: '/h/sessions/pending',
    data: '/h/sessions/data',
    icons: '/h/sessions/project-icons',
  });
});

test('every place of the audio core is under <folder>/audio/, the socket in its state folder', () => {
  expect(audioPlacesOf('/h')).toEqual({ dir: '/h/audio', state: '/h/audio/state', socket: '/h/audio/state/audio.sock', logs: '/h/audio/logs', models: '/h/audio/models' });
});

test('a test that sets no folder never gets the person\'s own', () => {
  expect(carrierHome()).toContain('carrier-test-home-');
});
