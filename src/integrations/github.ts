import { execFile, spawn } from 'node:child_process';
import { createInterface } from 'node:readline';
import { promisify } from 'node:util';
import { z } from 'zod';
import { epicSlicesQuery, epicSlicesResponse, pullRequestOf, pullRequestQuery, pullRequestResponse, sliceOf, threadsOf } from './github-graphql.ts';
import { redact } from '../logging/redact.ts';
import { AuthError, GitHubRejected, GitHubUnavailable, type GitHub, type LabelStyle, type PullRequestState, type RateLimit, type Slices } from '../orchestration/github.ts';

const execFileAsync = promisify(execFile);

export type GitHubProfile = { kind: 'forge'; agent: string } | { kind: 'gh' };

/** `profile` and `timeoutMs` are functions read at each call, so a reload reaches the next GitHub call. */
export interface GhGitHubOptions {
  profile: () => GitHubProfile;
  /** Where to run `gh`. Forge picks the App installation from this directory's `origin`, so it must be a clone under the repo's owner. */
  cwd: (repo: string) => string;
  /** Per call; the process is killed when it passes. */
  timeoutMs: () => number;
  /** Replaces `agent-forge` (forge profiles) or `gh` (gh profiles); for tests. */
  executable?: string;
}

const PER_PAGE = 100;
/** How long one listener lives: a Forge token lasts an hour, and one left behind by an engine that was killed ends by itself. */
const WATCH_FOR = '50m';
const watchedEvents = ['state.changed', 'head.changed', 'merge_conflict', 'review.submitted', 'check_suite.status.changed'].map((name) => `com.github.pull_request.${name}.v1`).join(',');
const repoPattern = /^[\w.-]+\/[\w.-]+$/;

// Forge reports every failure with exit 1, so credentials problems are told apart by their stderr.
const authStderr =
  /Agent not found:|Private key for .* not found or unreadable|App JWT was rejected|has no installations|Bad credentials|HTTP 401|not logged in|gh auth login/i;
const networkStderr =
  /error connecting|dial tcp|no such host|ENOTFOUND|ECONNRESET|ECONNREFUSED|ETIMEDOUT|EAI_AGAIN|network is unreachable|i\/o timeout|connection reset|TLS handshake/i;

/** Any non-2xx answer that is neither "GitHub is down" nor "bad credentials", e.g. 404 or 422. */
class HttpError extends GitHubRejected {
  constructor(status: number, body: string) {
    super(`GitHub answered HTTP ${status}: ${body.slice(0, 300)}`, status);
  }
}

const issueRow = z.object({ number: z.int().positive(), title: z.string(), labels: z.array(z.object({ name: z.string() })), pull_request: z.unknown().optional() });
// GitHub does not require `sub_issues_summary` on an issue.
const epicRow = issueRow.extend({ sub_issues_summary: z.object({ total: z.int().nonnegative(), completed: z.int().nonnegative() }).optional() });
const issueDetail = z.object({ state: z.enum(['open', 'closed']), labels: z.array(z.object({ name: z.string() })) });
const pullRow = z.object({
  number: z.int().positive(),
  state: z.enum(['open', 'closed']),
  merged_at: z.string().nullable(),
  body: z.string().nullable(),
  head: z.object({ sha: z.string().min(1), ref: z.string().min(1) }),
});
const labelRow = z.object({ name: z.string() });

const CLAIMS = 'carrier/claims/';
const claimRef = z.object({ ref: z.string(), object: z.object({ sha: z.string().regex(/^[0-9a-f]+$/), type: z.string() }) });
const claimCommit = z.object({ message: z.string() });
const claimMessage = z.strictObject({ v: z.literal(1), host: z.string().min(1) });
const headRow = z.object({ commit: z.object({ tree: z.object({ sha: z.string().min(1) }) }) });
const createdCommit = z.object({ sha: z.string().min(1) });

/** The host a claim's commit message names; null when it is not a claim. */
function claimHost(message: string) {
  try {
    return claimMessage.parse(JSON.parse(message)).host;
  } catch {
    return null;
  }
}

function retryAfterMs(headers: Record<string, string>) {
  const retryAfter = Number(headers['retry-after']);
  if (headers['retry-after'] !== undefined && Number.isFinite(retryAfter)) return retryAfter * 1000;
  const reset = Number(headers['x-ratelimit-reset']);
  if (headers['x-ratelimit-remaining'] === '0' && Number.isFinite(reset)) return Math.max(0, reset * 1000 - Date.now());
  return undefined;
}

function statusFailure(profile: string, status: number, headers: Record<string, string>, body: string) {
  const wait = retryAfterMs(headers);
  const rateLimited = status === 429 || (status === 403 && (wait !== undefined || /rate limit/i.test(body)));
  if (rateLimited) return new GitHubUnavailable('rate_limited', `HTTP ${status}`, wait);
  if (status >= 500) return new GitHubUnavailable('server_error', `HTTP ${status}`, wait);
  if (status === 401) return new AuthError(profile);
  return new HttpError(status, body);
}

// `gh api -i` prints the status line, the headers, a blank line and the body, also on errors.
function parseResponse(stdout: string) {
  const match = /^HTTP\/\S+ (\d{3})[^\n]*\n([\s\S]*?)\r?\n\r?\n([\s\S]*)$/.exec(stdout);
  if (!match) return null;
  const headers: Record<string, string> = {};
  for (const line of match[2]!.split(/\r?\n/)) {
    const colon = line.indexOf(':');
    if (colon > 0) headers[line.slice(0, colon).toLowerCase()] = line.slice(colon + 1).trim();
  }
  return { status: Number(match[1]), headers, body: match[3]! };
}

/** The REST bucket's numbers from the `x-ratelimit-*` headers; null when any is missing or malformed, and for the GraphQL bucket, which is separate. */
function rateLimitOf(headers: Record<string, string>): RateLimit | null {
  const resource = headers['x-ratelimit-resource'];
  if (resource !== undefined && resource !== 'core') return null;
  const [limit, remaining, reset] = ['limit', 'remaining', 'reset'].map((name) => (/^\d+$/.test(headers[`x-ratelimit-${name}`] ?? '') ? Number(headers[`x-ratelimit-${name}`]) : NaN));
  if (!Number.isSafeInteger(limit) || !Number.isSafeInteger(remaining) || !Number.isSafeInteger(reset)) return null;
  return { remaining: remaining!, limit: limit!, resetAt: reset! * 1000 };
}

export class GhGitHub implements GitHub {
  private readonly options: GhGitHubOptions;
  private latestRateLimit: RateLimit | null = null;
  /** By the claim's commit: a commit never changes, so each is read once. */
  private readonly claimHosts = new Map<string, string | null>();

  constructor(options: GhGitHubOptions) {
    this.options = options;
  }

  rateLimit() {
    return this.latestRateLimit;
  }

  /** Keeps the numbers of the latest answer, a failure included: the call that hit the limit says it is 0. */
  private track(headers: Record<string, string>) {
    this.latestRateLimit = rateLimitOf(headers) ?? this.latestRateLimit;
  }

  /** The program and the arguments before gh's own, for the profile in force. */
  private command() {
    const profile = this.options.profile();
    const { executable } = this.options;
    const [command, ...prefix] = profile.kind === 'forge' ? [executable ?? 'agent-forge', 'gh', profile.agent] : [executable ?? 'gh'];
    return { command: command!, prefix, profileName: profile.kind === 'forge' ? profile.agent : 'gh' };
  }

  /** One `gh api` call: argv separated, no shell. Returns the body of a 2xx answer, throws for anything else. */
  private async api(repo: string, args: string[]): Promise<string> {
    if (!repoPattern.test(repo)) throw new Error(`invalid repo "${repo}"`);
    const { command, prefix, profileName } = this.command();
    const timeout = this.options.timeoutMs();
    try {
      const { stdout } = await execFileAsync(command, [...prefix, 'api', '-i', ...args], {
        cwd: this.options.cwd(repo),
        timeout,
        maxBuffer: 64 * 1024 * 1024,
        encoding: 'utf8',
      });
      const response = parseResponse(stdout);
      if (!response) throw new Error(`unexpected gh output: ${stdout.slice(0, 200)}`);
      this.track(response.headers);
      if (response.status >= 300) throw statusFailure(profileName, response.status, response.headers, response.body);
      return response.body;
    } catch (error) {
      if (error instanceof GitHubUnavailable || error instanceof AuthError || error instanceof HttpError) throw error;
      const failed = error as { killed?: boolean; code?: unknown; stdout?: string; stderr?: string; message: string };
      // Exceeding maxBuffer also kills the child, but that is not a timeout.
      if (failed.killed && failed.code !== 'ERR_CHILD_PROCESS_STDIO_MAXBUFFER') throw new GitHubUnavailable('timeout', `timed out after ${timeout} ms`);
      const response = parseResponse(failed.stdout ?? '');
      if (response) {
        this.track(response.headers);
        throw statusFailure(profileName, response.status, response.headers, response.body);
      }
      const stderr = failed.stderr ?? '';
      if (authStderr.test(stderr)) throw new AuthError(profileName);
      if (networkStderr.test(stderr)) throw new GitHubUnavailable('network', redact(stderr).replace(/\s+/g, ' ').trim().slice(0, 300));
      throw new Error(`gh failed: ${(stderr || failed.message).trim().slice(0, 300)}`);
    }
  }

  private async get<T>(repo: string, path: string, schema: z.ZodType<T>): Promise<T> {
    return schema.parse(JSON.parse(await this.api(repo, [`repos/${repo}/${path}`])));
  }

  /** Pages of a list endpoint, fetched lazily until one comes back short. */
  private async *pages<T>(repo: string, path: string, params: Record<string, string>, row: z.ZodType<T>): AsyncGenerator<T[]> {
    for (let page = 1; ; page++) {
      const query = new URLSearchParams({ ...params, per_page: String(PER_PAGE), page: String(page) });
      const rows = await this.get(repo, `${path}?${query}`, z.array(row));
      yield rows;
      if (rows.length < PER_PAGE) return;
    }
  }

  async listOpenEpics(repo: string, label: string) {
    const epics: { issue: number; title: string; labels: string[]; slices: Slices | null }[] = [];
    for await (const rows of this.pages(repo, 'issues', { labels: label, state: 'open', sort: 'created', direction: 'asc' }, epicRow)) {
      for (const row of rows) {
        if (row.pull_request === undefined) epics.push({ issue: row.number, title: row.title, labels: row.labels.map((label) => label.name), slices: row.sub_issues_summary ? { done: row.sub_issues_summary.completed, total: row.sub_issues_summary.total } : null });
      }
    }
    return epics;
  }

  async readSlices(repo: string, issue: number) {
    const [owner = '', name = ''] = repo.split('/');
    const body = await this.api(repo, ['graphql', '-f', `query=${epicSlicesQuery}`, '-f', `owner=${owner}`, '-f', `name=${name}`, '-F', `number=${issue}`]);
    const { subIssues } = epicSlicesResponse.parse(JSON.parse(body)).data.repository.issue;
    return { slices: subIssues.nodes.map(sliceOf), truncated: subIssues.pageInfo.hasNextPage };
  }

  async readPullRequest(repo: string, number: number) {
    const [owner = '', name = ''] = repo.split('/');
    const body = await this.api(repo, ['graphql', '-f', `query=${pullRequestQuery}`, '-f', `owner=${owner}`, '-f', `name=${name}`, '-F', `number=${number}`]);
    const response = pullRequestResponse.parse(JSON.parse(body));
    // the state is not part of the block that is kept (it is a cache): it travels beside it, for whoever needs to know whether the PR ended
    return { pr: pullRequestOf(response), ...threadsOf(response), state: response.data.repository.pullRequest.state.toLowerCase() as PullRequestState };
  }

  watchPullRequest(repo: string, number: number, onChange: () => void, onEnd: (reason: string) => void) {
    if (!repoPattern.test(repo)) throw new Error(`invalid repo "${repo}"`);
    let stopped = false;
    let stopChild = () => {};
    const listen = () => {
      const { command, prefix } = this.command();
      const startedAt = Date.now();
      const args = [...prefix, 'event', 'listen', '--follow', '--timeout', WATCH_FOR, '--resource', `https://github.com/${repo}/pull/${number}`, '--event', watchedEvents];
      // its own process group: Forge runs gh as a child of its own, and both have to end
      const child = spawn(command, args, { cwd: this.options.cwd(repo), detached: true, stdio: ['ignore', 'pipe', 'pipe'] });
      stopChild = () => {
        try {
          if (child.pid !== undefined) process.kill(-child.pid, 'SIGTERM');
        } catch {
          // it had already ended
        }
      };
      let stderr = '';
      const lines = createInterface({ input: child.stderr });
      createInterface({ input: child.stdout }).on('line', () => stopped || onChange());
      lines.on('line', (line) => {
        if (stopped) return;
        if (line.startsWith('Listening')) onChange();
        else stderr = line;
      });
      let ended = false;
      const end = (reason: string) => {
        if (ended || stopped) return;
        ended = true;
        onEnd(redact(reason).slice(0, 300));
      };
      child.on('error', (error) => end(error.message));
      child.on('close', (code) => {
        if (stopped) return;
        // 8 is its time limit: it goes on with a new token. One that comes at once is not that, and would spin.
        if (code !== 8 || Date.now() - startedAt < 60_000) return end(stderr || `exit ${code}`);
        try {
          listen();
        } catch (error) {
          end((error as Error).message);
        }
      });
    };
    listen();
    return () => {
      stopped = true;
      stopChild();
    };
  }

  async getIssue(repo: string, issue: number) {
    const { state, labels } = await this.get(repo, `issues/${issue}`, issueDetail);
    return { state, labels: labels.map((label) => label.name) };
  }

  async getPullRequest(repo: string, number: number) {
    try {
      const pull = await this.get(repo, `pulls/${number}`, pullRow);
      return { state: pull.merged_at === null ? pull.state : ('merged' as const), body: pull.body ?? '', headSha: pull.head.sha, headRef: pull.head.ref };
    } catch (error) {
      if (error instanceof HttpError && error.status === 404) return null;
      throw error;
    }
  }

  async findPullRequest(repo: string, issue: number) {
    // Closing keywords GitHub honors, optionally with an explicit reference to this same repo.
    const closes = new RegExp(`\\b(?:close[sd]?|fix(?:e[sd])?|resolve[sd]?):?\\s+(?:${repo.replaceAll('.', '\\.')})?#${issue}(?!\\d)`, 'i');
    // Newest first: the epic's final PR is nearly always on the first page.
    for await (const rows of this.pages(repo, 'pulls', { state: 'all', sort: 'created', direction: 'desc' }, pullRow)) {
      const found = rows.find((pull) => closes.test(pull.body ?? ''));
      if (found) return { number: found.number, state: found.merged_at === null ? found.state : ('merged' as const), headSha: found.head.sha };
    }
    return null;
  }

  async setLabels(repo: string, issue: number, { add, remove }: { add: string[]; remove: string[] }) {
    // Add first so the issue is never left without its state label.
    if (add.length > 0) await this.api(repo, ['-X', 'POST', `repos/${repo}/issues/${issue}/labels`, ...add.flatMap((label) => ['-f', `labels[]=${label}`])]);
    for (const label of remove) {
      try {
        await this.api(repo, ['-X', 'DELETE', `repos/${repo}/issues/${issue}/labels/${encodeURIComponent(label)}`]);
      } catch (error) {
        // Removing a label the issue lacks is a no-op.
        if (!(error instanceof HttpError && error.status === 404 && /label does not exist/i.test(error.message))) throw error;
      }
    }
  }

  async listLabels(repo: string) {
    const names: string[] = [];
    for await (const rows of this.pages(repo, 'labels', {}, labelRow)) names.push(...rows.map((row) => row.name));
    return names;
  }

  async createLabel(repo: string, name: string, { color, description }: LabelStyle) {
    try {
      await this.api(repo, ['-X', 'POST', `repos/${repo}/labels`, '-f', `name=${name}`, '-f', `color=${color}`, '-f', `description=${description}`]);
    } catch (error) {
      if (!(error instanceof HttpError && error.status === 422 && /already_exists/.test(error.message))) throw error;
    }
  }

  async listClaims(repo: string) {
    // REST, because GraphQL does not return these refs. matching-refs does not paginate: one answer has them all.
    const refs = await this.get(repo, `git/matching-refs/${CLAIMS}`, z.array(claimRef));
    const claims = new Map<number, string | null>();
    for (const { ref, object } of refs) {
      const issue = ref.slice(`refs/${CLAIMS}`.length);
      if (!/^[1-9]\d*$/.test(issue)) continue;
      let host = object.type === 'commit' ? this.claimHosts.get(object.sha) : null;
      if (host === undefined) {
        host = claimHost((await this.get(repo, `git/commits/${object.sha}`, claimCommit)).message);
        this.claimHosts.set(object.sha, host);
      }
      claims.set(Number(issue), host);
    }
    return claims;
  }

  async createClaim(repo: string, issue: number, host: string) {
    // The claim's commit changes no file: it takes the tree of the default branch's head.
    const [head] = await this.get(repo, 'commits?per_page=1', z.tuple([headRow]));
    const message = JSON.stringify({ v: 1, host });
    const commit = createdCommit.parse(JSON.parse(await this.api(repo, ['-X', 'POST', `repos/${repo}/git/commits`, '-f', `message=${message}`, '-f', `tree=${head.commit.tree.sha}`])));
    try {
      await this.api(repo, ['-X', 'POST', `repos/${repo}/git/refs`, '-f', `ref=refs/${CLAIMS}${issue}`, '-f', `sha=${commit.sha}`]);
      return true;
    } catch (error) {
      if (error instanceof HttpError && error.status === 422 && /Reference already exists/.test(error.message)) return false;
      throw error;
    }
  }

  async deleteClaim(repo: string, issue: number) {
    try {
      await this.api(repo, ['-X', 'DELETE', `repos/${repo}/git/refs/${CLAIMS}${issue}`]);
    } catch (error) {
      // A plain 404 is also what a repository out of reach answers, so only the message about the ref counts.
      if (!(error instanceof HttpError && /Reference does not exist/.test(error.message))) throw error;
    }
  }
}
