import { chmodSync, mkdtempSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, describe, expect, test } from 'vitest';
import { AuthError, GitHubUnavailable } from '../orchestration/github.ts';
import { GhGitHub } from './github.ts';

// Stands in for `agent-forge`: logs its argv and answers with the first scripted reply whose `match`
// is contained in the joined arguments. No shell involved anywhere.
const fakeForge = `#!/usr/bin/env node
const fs = require('node:fs');
const path = require('node:path');
const dir = path.dirname(process.argv[1]);
const args = process.argv.slice(2);
fs.appendFileSync(path.join(dir, 'calls.jsonl'), JSON.stringify({ args, cwd: process.cwd() }) + '\\n');
const replies = JSON.parse(fs.readFileSync(path.join(dir, 'replies.json'), 'utf8'));
const reply = replies.find((r) => args.join(' ').includes(r.match)) ?? { stderr: 'no scripted reply', exit: 9 };
process.stderr.write(reply.stderr ?? '');
setTimeout(() => { process.stdout.write(reply.stdout ?? ''); process.exit(reply.exit ?? 0); }, reply.sleepMs ?? 0);
`;

type Reply = { match: string; stdout?: string; stderr?: string; exit?: number; sleepMs?: number };

const http = (status: number, body: unknown, headers: Record<string, string> = {}) =>
  `HTTP/2.0 ${status} X\r\n${Object.entries({ 'Content-Type': 'application/json', ...headers })
    .map(([k, v]) => `${k}: ${v}`)
    .join('\r\n')}\r\n\r\n${JSON.stringify(body)}`;
const ok = (body: unknown) => ({ stdout: http(200, body) });
const failure = (status: number, body: unknown, headers?: Record<string, string>) => ({ stdout: http(status, body, headers), exit: 1 });

let dir: string;
beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), 'carrier-gh-'));
  writeFileSync(join(dir, 'fake-forge'), fakeForge);
  chmodSync(join(dir, 'fake-forge'), 0o755);
});
afterEach(() => {
  rmSync(dir, { recursive: true, force: true });
});

function setup(replies: Reply[], timeoutMs = 10_000) {
  writeFileSync(join(dir, 'replies.json'), JSON.stringify(replies));
  const github = new GhGitHub({
    profile: () => ({ kind: 'forge', agent: 'bot' }),
    cwd: () => dir,
    timeoutMs: () => timeoutMs,
    executable: join(dir, 'fake-forge'),
  });
  const calls = () =>
    readFileSync(join(dir, 'calls.jsonl'), 'utf8').trim().split('\n').map((line) => JSON.parse(line) as { args: string[]; cwd: string });
  return { github, calls };
}

const repo = 'AshuLab/demo';

describe('invocation', () => {
  test('runs `agent-forge gh <agent> api` with separated argv in the given cwd; hostile arguments arrive literally', async () => {
    const { github, calls } = setup([{ match: 'POST', stdout: http(200, []) }, { match: '/labels/', stdout: 'HTTP/2.0 204 No Content\r\nX-A: b\r\n\r\n' }]);
    await github.setLabels(repo, 7, { add: ['x; rm -rf /'], remove: ['$(touch pwned)'] });
    const [post, del] = calls();
    expect(post?.args).toEqual(['gh', 'bot', 'api', '-i', '-X', 'POST', 'repos/AshuLab/demo/issues/7/labels', '-f', 'labels[]=x; rm -rf /']);
    expect(del?.args.at(-1)).toBe('repos/AshuLab/demo/issues/7/labels/%24(touch%20pwned)');
    expect(post?.cwd).toBe(realpathSync(dir));
  });

  test('a gh profile runs gh directly, without Forge arguments', async () => {
    writeFileSync(join(dir, 'replies.json'), JSON.stringify([{ match: 'labels', stdout: http(200, []) }]));
    const github = new GhGitHub({ profile: () => ({ kind: 'gh' }), cwd: () => dir, timeoutMs: () => 5000, executable: join(dir, 'fake-forge') });
    await github.listLabels(repo);
    expect(JSON.parse(readFileSync(join(dir, 'calls.jsonl'), 'utf8').trim()).args.slice(0, 2)).toEqual(['api', '-i']);
  });

  test('a repo that is not owner/name is refused before running anything', async () => {
    const { github } = setup([]);
    await expect(github.getIssue('a/b; rm -rf /', 1)).rejects.toThrow('invalid repo');
  });
});

describe('rate limit', () => {
  const headers = { 'X-RateLimit-Limit': '5000', 'X-RateLimit-Remaining': '4812', 'X-RateLimit-Reset': '1792618843', 'X-RateLimit-Resource': 'core' };
  const issue = { state: 'open', labels: [] };

  test('a failed call that carries the headers counts too', async () => {
    const { github } = setup([{ match: 'issues/1', ...failure(403, { message: 'API rate limit exceeded' }, { ...headers, 'X-RateLimit-Remaining': '0' }) }]);
    await github.getIssue(repo, 1).catch(() => {});
    expect(github.rateLimit()).toEqual({ remaining: 0, limit: 5000, resetAt: 1792618843000 });
  });

  test('the GraphQL bucket is a different limit and is not shown', async () => {
    const { github } = setup([{ match: 'issues/1', stdout: http(200, issue, { ...headers, 'X-RateLimit-Resource': 'graphql' }) }]);
    await github.getIssue(repo, 1);
    expect(github.rateLimit()).toBeNull();
  });
});

describe('responses', () => {
  test('a malformed response throws, it is never an empty list', async () => {
    const { github } = setup([{ match: 'issues', ...ok({ not: 'a list' }) }]);
    await expect(github.listOpenEpics(repo, 'solve:epic')).rejects.toThrow();
    const wrongShape = setup([{ match: 'issues', ...ok([{ number: 'x', title: 1 }]) }]);
    await expect(wrongShape.github.listOpenEpics(repo, 'solve:epic')).rejects.toThrow();
    const notJson = setup([{ match: 'issues', stdout: 'HTTP/2.0 200 OK\r\n\r\n<html>' }]);
    await expect(notJson.github.listOpenEpics(repo, 'solve:epic')).rejects.toThrow();
    const garbage = setup([{ match: 'issues', stdout: 'hello' }]);
    await expect(garbage.github.listOpenEpics(repo, 'solve:epic')).rejects.toThrow();
  });

  test('listOpenEpics returns every page, oldest first, and skips pull requests', async () => {
    const row = (number: number) => ({ number, title: `epic ${number}`, labels: [{ name: 'solve:epic', color: 'ededed' }, { name: 'bug' }] });
    const page1 = Array.from({ length: 100 }, (_, i) => row(i + 1));
    const page2 = [...Array.from({ length: 99 }, (_, i) => row(i + 101)), { ...row(999), pull_request: {} }];
    const page3 = [row(201)];
    const { github, calls } = setup([
      { match: '&page=1', ...ok(page1) },
      { match: '&page=2', ...ok(page2) },
      { match: '&page=3', ...ok(page3) },
    ]);
    const epics = await github.listOpenEpics(repo, 'solve:epic');
    expect(epics).toHaveLength(200);
    expect(epics.map((e) => e.issue)).not.toContain(999);
    expect(epics[0]).toEqual({ issue: 1, title: 'epic 1', labels: ['solve:epic', 'bug'], slices: null });
    expect(calls()).toHaveLength(3);
    expect(calls()[0]?.args.at(-1)).toContain('labels=solve%3Aepic&');
    expect(calls()[0]?.args.at(-1)).toContain('sort=created&direction=asc'); // the oldest first: the queue is first in, first out
  });

  test('listOpenEpics reads sub_issues_summary when GitHub sends it, null when it does not, and skips pull requests', async () => {
    const { github, calls } = setup([
      {
        match: 'labels=solve%3Aepic&',
        ...ok([
          { number: 31, title: 'done epic', labels: [{ name: 'solve:epic' }], sub_issues_summary: { total: 31, completed: 31, percent_completed: 100 } },
          { number: 32, title: 'half', labels: [], sub_issues_summary: { total: 4, completed: 1, percent_completed: 25 } },
          { number: 33, title: 'no summary', labels: [] },
          { number: 34, title: 'not an epic', labels: [], pull_request: {}, sub_issues_summary: { total: 1, completed: 0, percent_completed: 0 } },
        ]),
      },
    ]);
    expect(await github.listOpenEpics(repo, 'solve:epic')).toEqual([
      { issue: 31, title: 'done epic', labels: ['solve:epic'], slices: { done: 31, total: 31 } },
      { issue: 32, title: 'half', labels: [], slices: { done: 1, total: 4 } },
      { issue: 33, title: 'no summary', labels: [], slices: null },
    ]);
    expect(calls()).toHaveLength(1);
    expect(calls()[0]?.args.at(-1)).toContain('state=open');
    const wrong = setup([{ match: 'issues', ...ok([{ number: 1, title: 't', labels: [], sub_issues_summary: { total: 'x' } }]) }]);
    await expect(wrong.github.listOpenEpics(repo, 'solve:epic')).rejects.toThrow();
  });

  test('getIssue, getPullRequest and findPullRequest map the API shape', async () => {
    const pull = (number: number, body: string | null, merged_at: string | null, state = 'closed') => ({ number, state, merged_at, body, head: { sha: 'a'.repeat(40), ref: 'feat/demo/epic' } });
    const { github } = setup([
      { match: 'issues/5', ...ok({ state: 'open', labels: [{ name: 'solve:ready' }] }) },
      { match: 'pulls/10', ...ok(pull(10, null, '2026-01-01T00:00:00Z')) },
      { match: 'pulls/11', ...failure(404, { message: 'Not Found' }) },
      { match: 'pulls?', ...ok([pull(30, 'Closes #53', null, 'open'), pull(20, 'Fixes AshuLab/demo#5 and more', '2026-01-01T00:00:00Z')]) },
    ]);
    expect(await github.getIssue(repo, 5)).toEqual({ state: 'open', labels: ['solve:ready'] });
    expect(await github.getPullRequest(repo, 10)).toEqual({ state: 'merged', body: '', headSha: 'a'.repeat(40), headRef: 'feat/demo/epic' });
    expect(await github.getPullRequest(repo, 11)).toBeNull();
    expect(await github.findPullRequest(repo, 5)).toEqual({ number: 20, state: 'merged', headSha: 'a'.repeat(40) });
    expect(await github.findPullRequest(repo, 6)).toBeNull();
  });

  test('labels: listing pages, removing a label the issue lacks and re-creating an existing one are no-ops', async () => {
    const { github, calls } = setup([
      { match: 'labels?', ...ok([{ name: 'a' }]) },
      { match: 'DELETE', ...failure(404, { message: 'Label does not exist' }) },
      { match: 'name=taken', ...failure(422, { message: 'Validation Failed', errors: [{ code: 'already_exists' }] }) },
    ]);
    expect(await github.listLabels(repo)).toEqual(['a']);
    await github.setLabels(repo, 1, { add: [], remove: ['gone'] });
    await github.createLabel(repo, 'taken', { color: 'd93f0b', description: 'x' });
    expect(calls().at(-1)?.args.slice(-7)).toEqual(['repos/AshuLab/demo/labels', '-f', 'name=taken', '-f', 'color=d93f0b', '-f', 'description=x']);
  });
});

describe('claims', () => {
  const sha = (n: number) => n.toString(16).padStart(40, '0');
  const ref = (name: string | number, n: number, type = 'commit') => ({ ref: `refs/carrier/claims/${name}`, object: { sha: sha(n), type } });
  const commit = (n: number, message: string) => ({ match: `git/commits/${sha(n)}`, ...ok({ message }) });
  const head = { match: 'commits?per_page=1', ...ok([{ commit: { tree: { sha: 'tree1' } } }]) };
  const created = { match: 'POST repos/AshuLab/demo/git/commits', stdout: http(201, { sha: sha(9) }) };

  test('lists the host of each claim, null for what is not one, and leaves out a ref that is not an issue', async () => {
    const messages = ['{"v":1,"host":"a"}\n', 'hello', '{"v":2,"host":"a"}', '{"v":1,"host":""}', '{"v":1,"host":"a","x":1}'];
    const { github, calls } = setup([
      { match: 'matching-refs/carrier/claims/', ...ok([...messages.map((_, i) => ref(i + 1, i + 1)), ref(6, 6, 'blob'), ref('x', 7), ref('8/a', 8), ref('09', 9), ref(0, 10)]) },
      ...messages.map((message, i) => commit(i + 1, message)),
    ]);
    const expected = new Map([[1, 'a'], [2, null], [3, null], [4, null], [5, null], [6, null]]);
    expect(await github.listClaims(repo)).toEqual(expected);
    expect(await github.listClaims(repo)).toEqual(expected);
    expect(calls()).toHaveLength(2 + messages.length); // the second listing reads no commit again
  });

  test('a repository with no claims lists none, and one answer with more than a page of them lists them all', async () => {
    const none = setup([{ match: 'matching-refs', ...ok([]) }]);
    expect(await none.github.listClaims(repo)).toEqual(new Map());
    const many = setup([{ match: 'matching-refs', ...ok(Array.from({ length: 150 }, (_, i) => ref(i + 1, 1))) }, commit(1, '{"v":1,"host":"a"}')]);
    expect((await many.github.listClaims(repo)).size).toBe(150);
  });

  test('creating makes a commit on the tree of the default branch and then the ref', async () => {
    const { github, calls } = setup([head, created, { match: 'git/refs', stdout: http(201, {}) }]);
    expect(await github.createClaim(repo, 7, 'host-a')).toBe(true);
    expect(calls().map((call) => call.args.slice(4))).toEqual([
      ['repos/AshuLab/demo/commits?per_page=1'],
      ['-X', 'POST', 'repos/AshuLab/demo/git/commits', '-f', 'message={"v":1,"host":"host-a"}', '-f', 'tree=tree1'],
      ['-X', 'POST', 'repos/AshuLab/demo/git/refs', '-f', 'ref=refs/carrier/claims/7', '-f', `sha=${sha(9)}`],
    ]);
  });

  test('a claim that exists is false; any other 422 throws', async () => {
    const taken = setup([head, created, { match: 'git/refs', ...failure(422, { message: 'Reference already exists' }) }]);
    expect(await taken.github.createClaim(repo, 7, 'a')).toBe(false);
    expect(taken.calls()).toHaveLength(3); // nothing changes the one there
    const other = setup([head, created, { match: 'git/refs', ...failure(422, { message: 'Object does not exist' }) }]);
    await expect(other.github.createClaim(repo, 7, 'a')).rejects.toMatchObject({ status: 422 });
  });

  test('deleting one that is not there changes nothing; a 404 of the repository and another 422 throw', async () => {
    const there = setup([{ match: 'DELETE repos/AshuLab/demo/git/refs/carrier/claims/7', stdout: 'HTTP/2.0 204 No Content\r\nX-A: b\r\n\r\n' }]);
    await there.github.deleteClaim(repo, 7);
    const gone = setup([{ match: 'DELETE', ...failure(422, { message: 'Reference does not exist' }) }]);
    await gone.github.deleteClaim(repo, 7);
    for (const [status, message] of [[404, 'Not Found'], [422, 'Validation Failed']] as const) {
      const { github } = setup([{ match: 'DELETE', ...failure(status, { message }) }]);
      await expect(github.deleteClaim(repo, 7)).rejects.toMatchObject({ status });
    }
  });

  test.each([
    ['a rate limit', failure(429, { message: 'slow down' }), { kind: 'rate_limited' }],
    ['a 5xx', failure(502, { message: 'bad gateway' }), { kind: 'server_error' }],
    ['a rejected credential', failure(401, { message: 'Bad credentials' }), { message: 'auth error' }],
    ['a 404 of the repository', failure(404, { message: 'Not Found' }), { status: 404 }],
  ])('%s surfaces from every claim call as the port already says it', async (_name, reply, error) => {
    const { github } = setup([{ match: 'api', ...reply }]);
    await expect(github.listClaims(repo)).rejects.toMatchObject(error);
    await expect(github.createClaim(repo, 7, 'a')).rejects.toMatchObject(error);
    await expect(github.deleteClaim(repo, 7)).rejects.toMatchObject(error);
  });
});

describe('failures', () => {
  const unavailable = async (reply: Omit<Reply, 'match'>) => {
    const { github } = setup([{ match: 'issues/1', ...reply }]);
    const error = await github.getIssue(repo, 1).catch((e: unknown) => e);
    expect(error).toBeInstanceOf(GitHubUnavailable);
    return (error as GitHubUnavailable).retryAfterMs;
  };
  const messageOf = async (reply: Omit<Reply, 'match'>) => {
    const { github } = setup([{ match: 'issues/1', ...reply }]);
    const error = await github.getIssue(repo, 1).catch((e: unknown) => e);
    expect(error).toBeInstanceOf(GitHubUnavailable);
    return { kind: (error as GitHubUnavailable).kind, message: (error as GitHubUnavailable).message };
  };

  test('each failure says its kind and detail in the message', async () => {
    expect(await messageOf(failure(429, { message: 'slow down' }, { 'Retry-After': '60' }))).toEqual({ kind: 'rate_limited', message: 'GitHub unavailable (rate_limited: HTTP 429)' });
    expect(await messageOf(failure(403, { message: 'API rate limit exceeded' }))).toEqual({ kind: 'rate_limited', message: 'GitHub unavailable (rate_limited: HTTP 403)' });
    expect(await messageOf(failure(502, { message: 'bad gateway' }))).toEqual({ kind: 'server_error', message: 'GitHub unavailable (server_error: HTTP 502)' });
    expect(await messageOf(failure(503, {}, { 'Retry-After': '5' }))).toEqual({ kind: 'server_error', message: 'GitHub unavailable (server_error: HTTP 503)' });
    expect(await messageOf({ stderr: 'error connecting to api.github.com', exit: 1 })).toEqual({ kind: 'network', message: 'GitHub unavailable (network: error connecting to api.github.com)' });
  });

  test('a network stderr is redacted, on one line and cut to 300 characters in the message', async () => {
    const token = `ghp_${'a1B2'.repeat(9)}`;
    const { message } = await messageOf({ stderr: `error connecting to api.github.com\ntoken ${token}\n${'x'.repeat(400)}`, exit: 1 });
    expect(message).not.toContain(token);
    expect(message).toContain('[redacted]');
    expect(message).not.toContain('\n');
    const detail = message.slice('GitHub unavailable (network: '.length, -1);
    expect(detail.length).toBeLessThanOrEqual(300);
  });

  test('rate limit: Retry-After and the reset time become retryAfterMs', async () => {
    expect(await unavailable(failure(429, { message: 'slow down' }, { 'Retry-After': '60' }))).toBe(60_000);
    expect(await unavailable(failure(403, { message: 'You have exceeded a secondary rate limit' }, { 'retry-after': '30' }))).toBe(30_000);
    const reset = Math.floor(Date.now() / 1000) + 120;
    const wait = await unavailable(failure(403, { message: 'API rate limit exceeded' }, { 'X-RateLimit-Remaining': '0', 'X-RateLimit-Reset': String(reset) }));
    expect(wait).toBeGreaterThan(100_000);
    expect(wait).toBeLessThanOrEqual(120_000);
    expect(await unavailable(failure(403, { message: 'API rate limit exceeded' }))).toBeUndefined();
  });

  test('5xx and network errors are Unavailable', async () => {
    expect(await unavailable(failure(502, { message: 'bad gateway' }))).toBeUndefined();
    expect(await unavailable(failure(503, {}, { 'Retry-After': '5' }))).toBe(5000);
    expect(await unavailable({ stderr: 'error connecting to api.github.com\ncheck your internet connection', exit: 1 })).toBeUndefined();
    expect(await unavailable({ stderr: 'Get "https://api.github.com": dial tcp: lookup api.github.com: no such host', exit: 1 })).toBeUndefined();
  });

  test.each([
    ['Forge: unknown profile', '│\n■  Agent not found: no-such-agent'],
    ['gh: revoked token', 'gh: Bad credentials (HTTP 401)'],
  ])('auth error from stderr: %s', async (_name, stderr) => {
    const { github } = setup([{ match: 'issues/1', stderr, exit: 1 }]);
    await expect(github.getIssue(repo, 1)).rejects.toBeInstanceOf(AuthError);
  });

  test('HTTP 401 with a body is an AuthError', async () => {
    const { github } = setup([{ match: 'issues/1', ...failure(401, { message: 'Bad credentials' }) }]);
    await expect(github.getIssue(repo, 1)).rejects.toBeInstanceOf(AuthError);
  });

  test('Forge cwd and usage errors are plain errors, not auth', async () => {
    for (const stderr of ['■  GitHub App 1 is installed on 2 accounts (AshuLab, vemec). Launch from inside a repo under one of them.', '■  Usage: agent-forge gh <agent-name> <gh args...>']) {
      const { github } = setup([{ match: 'issues/1', stderr, exit: 1 }]);
      const error = await github.getIssue(repo, 1).catch((e: unknown) => e);
      expect(error).toBeInstanceOf(Error);
      expect(error).not.toBeInstanceOf(AuthError);
      expect(error).not.toBeInstanceOf(GitHubUnavailable);
    }
  });

  test('a call that outlives the timeout is cut and is Unavailable', async () => {
    const { github } = setup([{ match: 'issues/1', ...ok({}), sleepMs: 5000 }], 300);
    const started = Date.now();
    await expect(github.getIssue(repo, 1)).rejects.toMatchObject({ kind: 'timeout', message: 'GitHub unavailable (timeout: timed out after 300 ms)' });
    expect(Date.now() - started).toBeLessThan(4500); // the call sleeps 5 s
  });
});

describe('readSlices', () => {
  const recorded = readFileSync(new URL('./github-graphql-fixtures/epic-slices-large.json', import.meta.url), 'utf8');

  test('one graphql call with separated arguments; it returns the derived slices and that the list is partial', async () => {
    const { github, calls } = setup([{ match: 'graphql', stdout: `HTTP/2.0 200 OK\r\nContent-Type: application/json\r\n\r\n${recorded}` }]);
    const { slices, truncated } = await github.readSlices(repo, 111);
    expect(slices).toHaveLength(100);
    expect(truncated).toBe(true);
    expect(slices[1]).toMatchObject({ number: 201, state: 'closed', prNumber: 401 });
    expect(calls()).toHaveLength(1);
    const { args } = calls()[0]!;
    expect(args.slice(0, 4)).toEqual(['gh', 'bot', 'api', '-i']);
    expect(args).toEqual(expect.arrayContaining(['graphql', 'owner=AshuLab', 'name=demo', 'number=111']));
  });

  test('an answer that is not what the query asked for is an error, not an empty list', async () => {
    const { github } = setup([{ match: 'graphql', stdout: http(200, { data: null, errors: [{ message: 'Could not resolve' }] }) }]);
    await expect(github.readSlices(repo, 111)).rejects.toThrow();
  });
});

describe('readPullRequest', () => {
  const recorded = readFileSync(new URL('./github-graphql-fixtures/pr-checks-failing.json', import.meta.url), 'utf8');

  test('an answer that is not what the query asked for is an error', async () => {
    const { github } = setup([{ match: 'graphql', stdout: http(200, { data: null, errors: [{ message: 'Could not resolve' }] }) }]);
    await expect(github.readPullRequest(repo, 1)).rejects.toThrow();
  });
});

describe('watchPullRequest', () => {
  const heard = () => {
    const seen = { changes: 0, ends: [] as string[] };
    return { seen, onChange: () => void seen.changes++, onEnd: (reason: string) => void seen.ends.push(reason) };
  };

  test('each event and the start of the listening are a change; an end says why, once', async () => {
    const { github, calls } = setup([{ match: 'event listen', stderr: 'Listening for events.\nthe stream broke\n', stdout: '{"id":"1"}\n{"id":"2"}\n', exit: 1 }]);
    const { seen, onChange, onEnd } = heard();
    github.watchPullRequest(repo, 7, onChange, onEnd);
    await expect.poll(() => seen.ends).toEqual(['the stream broke']);
    expect(seen.changes).toBe(3);
    expect(calls()[0]!.args.slice(0, 5)).toEqual(['gh', 'bot', 'event', 'listen', '--follow']);
    expect(calls()[0]!.args).toContain(`https://github.com/${repo}/pull/7`);
  });

  test('a stopped watch ends its process and says nothing more', async () => {
    const { github, calls } = setup([{ match: 'event listen', stdout: '{"id":"1"}\n', sleepMs: 1500 }]);
    const { seen, onChange, onEnd } = heard();
    const stop = github.watchPullRequest(repo, 7, onChange, onEnd);
    await expect.poll(() => { try { return calls().length; } catch { return 0; } }).toBe(1);
    stop();
    await new Promise((resolve) => setTimeout(resolve, 1800));
    expect(seen).toEqual({ changes: 0, ends: [] });
  });
});
