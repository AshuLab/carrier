import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { catalogStore } from '../../../../src/client/host/catalog.ts';
import { askApart, beginFrom } from '../app/from-session.ts';
import type { SessionRow } from '../sessions/rows.ts';
import { fakeService, settled } from '../../../../src/client/base/fake.ts';
import { hostConnection } from '../../../../src/client/host/host.ts';
import { newSessionStore } from './new-session.ts';
import { canSend } from './state.ts';

beforeEach(() => void vi.useFakeTimers());
afterEach(() => void vi.useRealTimers());

const branch = (name: string) => ({ name, remote: name.startsWith('origin/') });
const repository = (folder: string, more: object = {}) => ({
  folder, git: true, bare: false, linkedWorktree: false, repo: { owner: 'acme', name: 'app' }, branch: 'main', defaultBranch: 'main', dirty: 0, branches: [branch('main'), branch('dev'), branch('origin/main')], fetchedAt: 1, ...more,
});
const options = [{ id: 'model', label: 'Model', current: 'a', values: [{ id: 'a', label: 'A' }, { id: 'b', label: 'B' }] }];

async function open({ newSession = {}, projects = [] as object[], agents = [{ name: 'gone', found: false }, { name: 'one', found: true }, { name: 'two', found: true }] } = {}) {
  const fake = fakeService();
  const host = hostConnection(fake.open, 100);
  const catalog = catalogStore(host);
  const draft = newSessionStore(host, catalog, { getItem: () => null, setItem: () => {} });
  catalog.start();
  draft.start();
  host.start();
  const answerCatalog = async (service: (typeof fake.opened)[number]) => {
    await service.reply(service.take('listProjects'), { rev: 'p', projects });
    await service.reply(service.take('offers'), { rev: 'o', scratch: true, agents, accounts: [] });
    await service.reply(service.take('getSessionsSettings'), { settings: { worktreeStart: 'remote', newSession: { agent: '', model: '', effort: '', access: {}, workIn: 'baseFolder', ...newSession } } });
    await service.reply(service.take('hostInfo'), { home: '/home', projectsFolder: '/home/projects' });
  };
  const service = fake.opened[0]!;
  service.hello();
  await answerCatalog(service);
  const agentAnswers = () => service.reply(service.take('agentOptions'), { options, commands: [] });
  const plan = async () => {
    void draft.send();
    await settled();
    return service.take('open').plan;
  };
  return { draft, catalog, service, fake, agentAnswers, plan, answerCatalog, ready: () => canSend(draft.state(), catalog.state()) };
}

test('starts with the first agent that can work, or the host\'s with its model, and sends only what was chosen', async () => {
  const plain = await open();
  expect(plain.draft.state().agent).toBe('one');
  await plain.agentAnswers();
  plain.draft.setText(' hi ');
  expect(plain.ready()).toBe(false); // nowhere yet
  plain.draft.chooseScratch();
  expect(plain.ready()).toBe(true);
  expect(await plain.plan()).toEqual({ workspace: { kind: 'scratch' }, agent: 'one', text: 'hi' });

  const own = await open({ newSession: { agent: 'two', model: 'b', effort: 'none', workIn: 'newWorktree' } });
  own.draft.chooseScratch();
  own.draft.setText('hi');
  void own.draft.send(); // before the agent has said what it offers: the host's model is not lost
  await settled();
  expect(own.service.sent.some((request) => request.cmd === 'open')).toBe(false);
  await own.agentAnswers();
  await settled();
  expect(own.service.take('open').plan).toEqual({ workspace: { kind: 'scratch' }, agent: 'two', text: 'hi', options: { model: 'b' } });
});

test('a folder is read and its remote branches brought; what is answered about the one before is dropped', async () => {
  const { draft, service, agentAnswers, plan } = await open();
  await agentAnswers();
  void draft.chooseFolder('/one');
  const slow = service.take('workspace');
  void draft.chooseFolder('/two');
  await service.reply(service.take('workspace'), repository('/two'));
  await service.reply(slow, repository('/one'));
  expect(draft.state().info?.folder).toBe('/two');
  const fetch = service.take('fetch');
  expect(fetch).toMatchObject({ folder: '/two', ifStale: true });
  await service.refuse(fetch, 'git.failed');
  expect(draft.state()).toMatchObject({ unreachable: true, fetching: false, info: { folder: '/two' } });

  draft.chooseBranch('dev');
  draft.setText('go');
  expect(await plan()).toEqual({ workspace: { kind: 'folder', folder: '/two' }, agent: 'one', text: 'go', branch: 'dev' });
});

test('a worktree has a free name, and a typed one is asked about when the typing stops and blocks the send when taken', async () => {
  const { draft, service, agentAnswers, plan, ready } = await open({ newSession: { workIn: 'newWorktree' } });
  await agentAnswers();
  draft.setText('go');
  void draft.chooseFolder('/w');
  await service.reply(service.take('workspace'), repository('/w'));
  expect([draft.state().worktree, ready()]).toEqual([true, false]);
  await service.reply(service.take('suggestName'), { name: 'red-fox' });
  expect([draft.state().name, ready()]).toEqual(['red-fox', true]);

  draft.setName('ta');
  draft.setName('taken');
  await vi.advanceTimersByTimeAsync(400);
  const check = service.take('checkName');
  expect(check).toMatchObject({ folder: '/w', name: 'taken' });
  await service.reply(check, { valid: true, free: false, reason: 'It exists' });
  expect(draft.state()).toMatchObject({ nameState: 'problem', nameReason: 'It exists' });
  expect(ready()).toBe(false);
  draft.setName('mine');
  await vi.advanceTimersByTimeAsync(400);
  await service.reply(service.take('checkName'), { valid: true, free: true });
  draft.chooseBranch('main', 'local');
  expect(await plan()).toMatchObject({ branch: 'main', worktree: { name: 'mine', startFrom: 'local' } });
});

test('one begun from a session is cut from its branch where the project has it, and one that asks about it names it and quotes it', async () => {
  const { draft, service, agentAnswers, plan } = await open();
  await agentAnswers();
  const chooseHost = vi.fn();
  const app = { hosts: { find: () => ({ newSession: draft }) }, where: { chooseHost } } as unknown as Parameters<typeof beginFrom>[0];
  const row = (branch: string | undefined, scratch = false) => ({ hostId: 'far', base: '/w', session: { id: 's1', title: 'The login', scratch, workspace: branch === undefined ? { kind: 'folder' } : { kind: 'worktree', branch } } }) as unknown as SessionRow;
  const branches = [branch('main'), branch('mine'), branch('origin/main'), branch('origin/pushed')];

  beginFrom(app, row('mine'));
  expect(chooseHost).toHaveBeenCalledWith('far');
  await service.reply(service.take('workspace'), repository('/w', { branches }));
  await service.reply(service.take('suggestName'), { name: 'red-fox' });
  expect(draft.state()).toMatchObject({ worktree: true, picked: 'mine', side: 'local', name: 'red-fox' });
  beginFrom(app, row('gone'));
  await service.reply(service.take('workspace'), repository('/w', { branches }));
  expect(draft.state()).toMatchObject({ worktree: false, picked: undefined });
  beginFrom(app, row(undefined, true));
  expect(draft.state().place).toEqual({ kind: 'scratch' });

  draft.setText('why?');
  askApart(app, row('pushed'), 'Because of this');
  await service.reply(service.take('workspace'), repository('/w', { branches }));
  await service.reply(service.take('suggestName'), { name: 'blue-owl' });
  expect(await plan()).toMatchObject({ text: '> Because of this\n\n@The login why?', branch: 'pushed', worktree: { name: 'blue-owl', startFrom: 'remote' }, references: [{ kind: 'session', sessionId: 's1' }] });
});

test('a project brings its own agent, branch and place, and another clone of it is the project', async () => {
  const { draft, service, agentAnswers } = await open({ projects: [{ path: '~/app', repo: 'Acme/App', status: 'ok', isGit: true, defaults: { agent: 'two', model: 'b', workIn: 'worktree', baseBranch: 'dev' } }] });
  await agentAnswers();
  void draft.chooseFolder('/elsewhere/app');
  await service.reply(service.take('workspace'), repository('/elsewhere/app'));
  const real = service.take('workspace');
  expect(real).toMatchObject({ folder: '~/app' });
  await service.reply(real, repository('/home/app'));
  await agentAnswers();
  await service.reply(service.take('suggestName'), { name: 'red-fox' });
  expect(draft.state()).toMatchObject({ agent: 'two', chosen: { model: 'b' }, picked: 'dev', worktree: true, name: 'red-fox', place: { folder: '~/app' } });
});

test('a repository that is not cloned lists the branches of GitHub, and the host names its worktree', async () => {
  const { draft, service, agentAnswers, plan } = await open({ newSession: { workIn: 'newWorktree' } });
  await agentAnswers();
  void draft.chooseRepo('acme/new');
  await settled();
  const there = service.take('workspace');
  expect(there).toMatchObject({ folder: '/home/projects/acme/new' });
  await service.refuse(there, 'folder.missing');
  await service.reply(service.take('repoBranches'), { default: 'main', branches: ['dev'], hasMore: true });
  expect(draft.state()).toMatchObject({ place: { toClone: true }, branchesPartial: true, info: { branches: [{ name: 'main' }, { name: 'dev' }] } });
  draft.setText('go');
  expect(await plan()).toEqual({ workspace: { kind: 'repo', repo: 'acme/new' }, agent: 'one', text: 'go', branch: 'main', worktree: {} });
  expect(service.sent.filter((request) => ['fetch', 'suggestName'].includes(request.cmd))).toEqual([]);
});

test('a refused send keeps everything; one that goes leaves a blank draft and gives back what was typed meanwhile', async () => {
  const { draft, service, agentAnswers } = await open();
  await agentAnswers();
  draft.chooseScratch();
  draft.setText('go');
  void draft.saveDraft();
  const { draftId } = service.take('saveNewDraft');
  void draft.send();
  await settled();
  await service.refuse(service.take('open'), 'agent.unknown');
  expect(draft.state()).toMatchObject({ text: 'go', place: { kind: 'scratch' }, problem: { code: 'agent.unknown' }, sending: false });

  const sent = draft.send();
  await settled();
  draft.setText('go and more');
  await service.reply(service.take('open'), { session: { id: 's' } });
  expect(await sent).toEqual({ sessionId: 's', message: 'go', typedSince: 'and more' });
  expect(draft.state()).toMatchObject({ text: '', place: undefined, draftId: undefined, sending: false, agent: 'one' });
  expect(service.take('deleteNewDraft')).toMatchObject({ draftId });
  await vi.advanceTimersByTimeAsync(1000);
  expect(service.sent.filter((request) => request.cmd === 'saveNewDraft')).toEqual([]); // it is not kept again after it was sent
});

test('a kept draft follows its changes, is opened with what it says over the defaults, and is lost by no failure', async () => {
  const { draft, service, agentAnswers } = await open({ newSession: { workIn: 'newWorktree' } });
  await agentAnswers();
  draft.setText('first');
  draft.show()();
  await settled();
  await service.refuse(service.take('saveNewDraft'), 'request.internal');
  expect(draft.state().text).toBe('first');

  void draft.openDraft({ id: 'd', text: 'kept', files: [{ id: 'f', name: 'a.txt', path: '/p/f/a.txt', size: 3 }], references: [], updatedAt: 1, plan: { workspaceKind: 'folder', folder: '/w', worktree: false, branch: 'dev', agent: 'two', options: { model: 'b' } } });
  await service.reply(service.take('saveNewDraft'), {});
  await service.reply(service.take('workspace'), repository('/w'));
  await agentAnswers();
  expect(draft.state()).toMatchObject({ text: 'kept', draftId: 'd', worktree: false, picked: 'dev', agent: 'two', chosen: { model: 'b' } });
  await vi.advanceTimersByTimeAsync(1000);
  service.sent.length = 0;
  draft.setText('kept, and');
  draft.setText('kept, and more');
  await vi.advanceTimersByTimeAsync(500);
  expect(service.take('saveNewDraft')).toMatchObject({ draftId: 'd', text: 'kept, and more', files: [{ id: 'f' }], plan: { folder: '/w', branch: 'dev', agent: 'two', options: { model: 'b' } } });
  expect(service.sent).toEqual([]);
});

test('what is written goes to the host when its screen is left, and stays for who comes back before that', async () => {
  const { draft, service, agentAnswers } = await open();
  await agentAnswers();
  draft.show()();
  await settled();
  expect(service.sent.filter(({ cmd }) => cmd === 'saveNewDraft')).toEqual([]); // nothing was written
  draft.setText('first');
  draft.show()();
  await settled();
  const back = draft.show();
  await service.reply(service.take('saveNewDraft'), {});
  expect(draft.state().text).toBe('first');
  back();
  await settled();
  const again = service.take('saveNewDraft');
  expect(again).toMatchObject({ draftId: draft.state().draftId, text: 'first' });
  await service.reply(again, {});
  expect(draft.state()).toMatchObject({ text: '', draftId: undefined });
});

test('what could not be read for lack of a connection is read when it is back', async () => {
  const { draft, service, fake, answerCatalog } = await open();
  void draft.chooseFolder('/w');
  service.end('lost');
  await settled();
  expect(draft.state().placeProblem).toBeDefined();
  await vi.advanceTimersByTimeAsync(100);
  const next = fake.opened[1]!;
  next.hello();
  await answerCatalog(next);
  await next.reply(next.take('workspace'), repository('/w'));
  await next.reply(next.take('agentOptions'), { options, commands: [] });
  expect(draft.state()).toMatchObject({ placeProblem: undefined, optionsProblem: undefined, info: { folder: '/w' }, loadingOptions: false });
});
