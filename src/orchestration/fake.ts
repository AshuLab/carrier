import type { QuotaSnapshot, QuotaTarget } from '../usage/types.ts';
import type { Clock } from './clock.ts';
import type { QuotaReader } from './quota.ts';
import { AuthError, GitHubRejected, GitHubUnavailable, defaultLabels, hasLabel, type EpicSlice, type PullRequestBlock, type PullRequestState, type ReviewThread, type GitHub, type LabelStyle, type RateLimit, type Slices } from './github.ts';

export class FakeGitHub implements GitHub {
  /** What rateLimit answers. */
  limit: RateLimit | null = null;
  rateLimit() {
    return this.limit;
  }
  /** The ready label the tests run with: an entry of `ready` is listed while its issue has it. */
  readyLabel: () => string = () => defaultLabels.ready;
  /** The label that asks for a triage, which the tests run with: listing by it gives the open issues that carry it. */
  triageLabel: () => string = () => defaultLabels.triage;
  /** The epics GitHub lists as open besides `openEpics`; their labels are the issue's, as GitHub lists them, and the engine reads `ready` from them. */
  ready: Record<string, { issue: number; title: string }[]> = {};
  unavailable: GitHubUnavailable | null = null;
  /** The open epics with their slice progress, by repo; the title defaults to empty and the labels to the issue's. */
  openEpics: Record<string, { issue: number; title?: string; slices: Slices | null }[]> = {};
  /** The epic label every listOpenEpics call asked for. */
  openEpicsAsked: string[] = [];
  /** Makes listOpenEpics fail while the rest works. */
  openEpicsUnavailable: GitHubUnavailable | null = null;
  /** What readSlices answers, by `repo#issue`; an epic not listed has no slices. */
  slices: Record<string, { slices: EpicSlice[]; truncated?: boolean }> = {};
  /** Makes readSlices fail while the rest works. */
  slicesUnavailable: GitHubUnavailable | null = null;
  /** Every slice read that reached the port, as `repo#issue`. */
  sliceReads: string[] = [];
  slicesGate: Promise<void> | null = null;
  /** What readPullRequest answers, by `repo#number`; a pull request not listed does not exist. */
  pullRequestBlocks: Record<string, PullRequestBlock> = {};
  /** The review threads readPullRequest answers with, by `repo#number`; a pull request not listed has none. */
  reviewThreads: Record<string, { threads: ReviewThread[]; truncated?: boolean }> = {};
  /** Makes readPullRequest fail while the rest works. */
  pullRequestUnavailable: GitHubUnavailable | null = null;
  /** Every pull request read that reached the port, as `repo#number`. */
  pullRequestReads: string[] = [];
  /** The pull requests being watched, by `repo#number`: a test calls them as GitHub would. */
  watches = new Map<string, { onChange: () => void; onEnd: (reason: string) => void }>();
  /** Makes setLabels fail while the rest works. */
  setLabelsUnavailable: GitHubUnavailable | null = null;
  issues: Record<string, { state: 'open' | 'closed'; labels: string[] }> = {};
  pulls: Record<string, { state: PullRequestState; body: string; headSha: string; headRef?: string }> = {};
  repoLabels: Record<string, string[]> = {};
  created: string[] = [];
  /** The colour and description each label was created with. */
  styles: Record<string, LabelStyle> = {};
  calls = 0;
  /** Makes every call fail like Forge rejecting the orchestrator's profile. */
  authError: AuthError | null = null;
  /** The host of each claim, by `repo#issue`; null for one that cannot be read. Two engines on one fake share them. */
  claims: Record<string, string | null> = {};
  /** Each makes one claim call fail while the rest works. */
  listClaimsUnavailable: GitHubUnavailable | GitHubRejected | null = null;
  createClaimUnavailable: GitHubUnavailable | GitHubRejected | null = null;
  deleteClaimUnavailable: GitHubUnavailable | GitHubRejected | null = null;
  /** Every call that reached the port, failed or not. */
  attempts = 0;

  /** Issues (`repo#issue`) and repos GitHub answers 404 for, on every call that names them; like GitHub, a missing repo answers 404 for its issues too. */
  missingIssues = new Set<string>();
  missingRepos = new Set<string>();

  private guard(repo?: string, issue?: number) {
    this.attempts++;
    if (this.authError) throw this.authError;
    if (repo !== undefined && (this.missingRepos.has(repo) || (issue !== undefined && this.missingIssues.has(`${repo}#${issue}`)))) throw new GitHubRejected('GitHub answered HTTP 404: Not Found', 404);
  }

  /** An issue not set up by the test is open and ready. */
  issue(repo: string, issue: number) {
    return (this.issues[`${repo}#${issue}`] ??= { state: 'open', labels: [defaultLabels.ready] });
  }

  /** One listing of the repo: `openEpics` and the `ready` ones that still have the ready label, each with the labels of its issue; the title defaults to empty and the progress to none. */
  async listOpenEpics(repo: string, label: string) {
    this.guard(repo);
    this.calls++;
    const failure = this.unavailable ?? this.openEpicsUnavailable;
    if (failure) throw failure;
    this.openEpicsAsked.push(label);
    if (label === this.triageLabel()) {
      return Object.entries(this.issues).filter(([key, { state, labels }]) => key.startsWith(`${repo}#`) && state === 'open' && hasLabel(labels, label))
        .map(([key, { labels }]) => ({ issue: Number(key.split('#')[1]), title: '', labels: [...labels], slices: null }));
    }
    const epics = (this.openEpics[repo] ?? []).map((epic) => ({ title: '', ...epic, labels: [...(this.issues[`${repo}#${epic.issue}`]?.labels ?? [])] }));
    for (const ready of this.ready[repo] ?? []) {
      const { labels } = this.issue(repo, ready.issue);
      if (hasLabel(labels, this.readyLabel()) && !epics.some((e) => e.issue === ready.issue)) epics.push({ ...ready, slices: null, labels: [...labels] });
    }
    return epics;
  }

  async readSlices(repo: string, issue: number) {
    this.guard(repo, issue);
    this.sliceReads.push(`${repo}#${issue}`);
    if (this.slicesUnavailable) throw this.slicesUnavailable;
    const found = this.slices[`${repo}#${issue}`];
    await this.slicesGate; // a test holds the answer here: it was read above, it arrives when the gate opens
    return { slices: found?.slices.map((s) => ({ ...s })) ?? [], truncated: found?.truncated ?? false };
  }

  async readPullRequest(repo: string, number: number) {
    this.guard(repo);
    this.pullRequestReads.push(`${repo}#${number}`);
    if (this.pullRequestUnavailable) throw this.pullRequestUnavailable;
    const found = this.pullRequestBlocks[`${repo}#${number}`];
    if (found === undefined) return null;
    const read = this.reviewThreads[`${repo}#${number}`];
    return { pr: { ...found, checks: found.checks && { ...found.checks } }, threads: read?.threads.map((t) => ({ ...t })) ?? [], truncated: read?.truncated ?? false, state: this.pulls[`${repo}#${number}`]?.state ?? 'open' };
  }

  watchPullRequest(repo: string, number: number, onChange: () => void, onEnd: (reason: string) => void) {
    const watch = { onChange, onEnd };
    this.watches.set(`${repo}#${number}`, watch);
    return () => void this.watches.delete(`${repo}#${number}`);
  }

  async getIssue(repo: string, issue: number) {
    this.guard(repo, issue);
    const { state, labels } = this.issue(repo, issue);
    return { state, labels: [...labels] };
  }

  async getPullRequest(repo: string, number: number) {
    this.guard(repo);
    if (this.unavailable) throw this.unavailable;
    const pull = this.pulls[`${repo}#${number}`];
    return pull ? { ...pull, headRef: pull.headRef ?? 'feat/epic/epic' } : null;
  }

  async findPullRequest(repo: string, issue: number) {
    this.guard(repo);
    if (this.unavailable) throw this.unavailable;
    for (const [key, { state, body, headSha }] of Object.entries(this.pulls)) {
      if (key.startsWith(`${repo}#`) && new RegExp(`\\bcloses #${issue}(?!\\d)`, 'i').test(body)) return { number: Number(key.split('#')[1]), state, headSha };
    }
    return null;
  }

  async setLabels(repo: string, issue: number, { add, remove }: { add: string[]; remove: string[] }) {
    this.guard(repo, issue);
    if (this.setLabelsUnavailable) throw this.setLabelsUnavailable;
    const found = this.issue(repo, issue);
    found.labels = [...new Set([...found.labels.filter((l) => !hasLabel(remove, l)), ...add])];
  }

  async listLabels(repo: string) {
    this.guard(repo);
    return [...(this.repoLabels[repo] ?? [])];
  }

  async createLabel(repo: string, name: string, style: LabelStyle) {
    this.guard(repo);
    this.styles[name] = style;
    (this.repoLabels[repo] ??= []).push(name);
    this.created.push(`${repo}:${name}`);
  }

  private guardClaim(repo: string, failure: GitHubUnavailable | GitHubRejected | null) {
    this.guard(repo);
    const found = this.unavailable ?? failure;
    if (found) throw found;
  }

  async listClaims(repo: string) {
    this.guardClaim(repo, this.listClaimsUnavailable);
    return new Map(Object.entries(this.claims).filter(([key]) => key.startsWith(`${repo}#`)).map(([key, host]) => [Number(key.split('#')[1]), host]));
  }

  async createClaim(repo: string, issue: number, host: string) {
    this.guardClaim(repo, this.createClaimUnavailable);
    const key = `${repo}#${issue}`;
    if (key in this.claims) return false;
    this.claims[key] = host;
    return true;
  }

  async deleteClaim(repo: string, issue: number) {
    this.guardClaim(repo, this.deleteClaimUnavailable);
    delete this.claims[`${repo}#${issue}`];
  }
}

export class FakeClock implements Clock {
  time = 0;
  private timers: { at: number; fn: () => Promise<void> }[] = [];

  now() {
    return this.time;
  }

  after(ms: number, fn: () => Promise<void>) {
    const timer = { at: this.time + ms, fn };
    this.timers.push(timer);
    return () => {
      this.timers = this.timers.filter((t) => t !== timer);
    };
  }

  /** Moves time forward, running due timers in order and waiting for each to finish. */
  async advance(ms: number) {
    const target = this.time + ms;
    for (;;) {
      const next = this.timers.filter((t) => t.at <= target).sort((a, b) => a.at - b.at)[0];
      if (!next) break;
      this.timers = this.timers.filter((t) => t !== next);
      this.time = next.at;
      await next.fn();
    }
    this.time = target;
  }
}

/** The quota port: answers the snapshot set for an account (its `configDir`, else its provider); an account not set up is unavailable. */
export class FakeQuota {
  snapshots: Record<string, QuotaSnapshot> = {};
  /** Makes every read throw. */
  failing = false;
  /** Every target a read reached the port with. */
  asked: QuotaTarget[] = [];

  read: QuotaReader = async (target) => {
    this.asked.push(target);
    if (this.failing) throw new Error('the probe blew up');
    return this.snapshots[target.configDir ?? target.provider] ?? { provider: target.provider, status: 'unavailable', checkedAt: 0, windows: [] };
  };
}
