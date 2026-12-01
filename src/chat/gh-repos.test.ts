import { beforeEach, expect, test, vi } from 'vitest';

const execFile = vi.hoisted(() => vi.fn());
vi.mock('node:child_process', () => ({ execFile }));

const { ghRepos, ghBranches, ghToken } = await import('./projects.ts');

beforeEach(() => {
  execFile.mockReset();
  execFile.mockImplementation((_cmd: string, _args: string[], _opts: object, done: (error: null, out: { stdout: string }) => void) => done(null, { stdout: '0\n' }));
});

test('the chat lists every repository the login can read: collaborator included and no filter on push permission', async () => {
  await ghRepos(1, 1000);
  const args = execFile.mock.calls[0]![1] as string[];
  expect(args.join(' ')).toContain('affiliation=owner,collaborator,organization_member');
  expect(args.join(' ')).not.toContain('permissions.push');
});

test('the branches of a repository are the default one and the first hundred, with hasMore when that page was full', async () => {
  const names = Array.from({ length: 100 }, (_, i) => `b${i}`);
  execFile.mockImplementation((_cmd: string, args: string[], _opts: object, done: (error: null, out: { stdout: string }) => void) => done(null, { stdout: args.some((arg) => arg.includes('/branches')) ? `${names.join('\n')}\n` : '{"default":"trunk","private":true,"description":"The app"}\n' }));
  expect(await ghBranches('acme/app', 1000)).toEqual({ default: 'trunk', branches: names, hasMore: true, private: true, description: 'The app' });
  // GitHub's null description is no description
  execFile.mockImplementation((_cmd: string, args: string[], _opts: object, done: (error: null, out: { stdout: string }) => void) => done(null, { stdout: args.some((arg) => arg.includes('/branches')) ? 'main\n' : '{"default":"main","private":false,"description":null}\n' }));
  expect(await ghBranches('acme/app', 1000)).toEqual({ default: 'main', branches: ['main'], hasMore: false, private: false });
  const asked = execFile.mock.calls.map((call) => (call[1] as string[]).join(' '));
  expect(asked).toEqual(expect.arrayContaining([expect.stringContaining('api repos/acme/app --jq'), expect.stringContaining('api repos/acme/app/branches?per_page=100 --jq')]));
});

test('a gh that took too long to give the token is not taken for one that is signed out', async () => {
  execFile.mockImplementation((_cmd: string, _args: string[], _opts: object, done: (error: object, out: string) => void) => done({ killed: true, code: null }, ''));
  await expect(ghToken()).rejects.toThrow('took too long');
  execFile.mockImplementation((_cmd: string, _args: string[], _opts: object, done: (error: object, out: string) => void) => done({ code: 1 }, ''));
  await expect(ghToken()).rejects.toThrow('not signed in');
});

test('a repository gh cannot find says so in the words of a clone, and another gh failure keeps its own', async () => {
  execFile.mockImplementation((_cmd: string, _args: string[], _opts: object, done: (error: object, out: string) => void) => done({ code: 1, stderr: 'gh: Not Found (HTTP 404)' }, ''));
  await expect(ghBranches('acme/secret', 1000)).rejects.toThrow('acme/secret was not found, or your GitHub login cannot see it');
  execFile.mockImplementation((_cmd: string, _args: string[], _opts: object, done: (error: object, out: string) => void) => done({ code: 4, stderr: 'To get started with GitHub CLI, please run:  gh auth login' }, ''));
  await expect(ghBranches('acme/secret', 1000)).rejects.toThrow('gh is not signed in');
});
