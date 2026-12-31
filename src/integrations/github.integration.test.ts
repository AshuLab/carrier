import { execFileSync } from 'node:child_process';
import { randomInt, randomUUID } from 'node:crypto';
import { describe, expect, test } from 'vitest';
import { defaultLabels, labelStyles } from '../orchestration/github.ts';

const { ready: readyLabel, running: runningLabel } = defaultLabels;
const ownedLabels = [defaultLabels.running, defaultLabels.readyForTest, defaultLabels.needsHuman];
const styleOf = (label: string) => (label === defaultLabels.running ? labelStyles.running : label === defaultLabels.readyForTest ? labelStyles.readyForTest : labelStyles.needsHuman);
import { GhGitHub } from './github.ts';

// Runs against a real repo through Forge, so it only runs when all three are set explicitly:
//   CARRIER_IT_REPO=owner/name  CARRIER_IT_FORGE_AGENT=<agent in the Forge registry>
//   CARRIER_IT_CWD=<a clone whose origin is under the same owner; Forge picks the installation from it>
// A second case reads the review threads of a pull request of your choice, and only runs with CARRIER_IT_PR=<its number> set as well (read only).
// It creates one throwaway issue, any missing labels and a claim on an issue number no repo reaches, and closes/deletes them at the end.
const { CARRIER_IT_REPO: repo, CARRIER_IT_FORGE_AGENT: agent, CARRIER_IT_CWD: cwd } = process.env;
const enabled = Boolean(repo && agent && cwd);
if (!enabled) console.warn('GitHub integration test skipped: set CARRIER_IT_REPO, CARRIER_IT_FORGE_AGENT and CARRIER_IT_CWD to run it.');

describe.skipIf(!enabled)('GhGitHub against a real repo', () => {
  test(
    'lists a ready epic, creates the missing labels and swaps ready for running',
    async () => {
      const github = new GhGitHub({ profile: () => ({ kind: 'forge', agent: agent! }), cwd: () => cwd!, timeoutMs: () => 30_000 });
      const forge = (args: string[]) => execFileSync('agent-forge', ['gh', agent!, ...args], { cwd, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] });
      const created: string[] = [];
      let issue: number | undefined;
      try {
        const existing = await github.listLabels(repo!);
        for (const label of [readyLabel, ...ownedLabels]) {
          if (existing.includes(label)) continue;
          await github.createLabel(repo!, label, label === readyLabel ? { color: '0e8a16', description: 'Epic ready to run' } : styleOf(label));
          created.push(label);
        }
        const labels = await github.listLabels(repo!);
        for (const label of [readyLabel, ...ownedLabels]) expect(labels).toContain(label);
        // Creating one that exists is a no-op.
        await github.createLabel(repo!, runningLabel, labelStyles.running);

        const title = '[carrier spike] adapter test - safe to close';
        issue = (JSON.parse(forge(['api', '-X', 'POST', `repos/${repo}/issues`, '-f', `title=${title}`, '-f', 'body=Throwaway issue from the Carrier adapter integration test.'])) as { number: number }).number;
        await github.setLabels(repo!, issue, { add: [readyLabel], remove: [] });
        expect(await github.getIssue(repo!, issue)).toEqual({ state: 'open', labels: [readyLabel] });
        expect(await github.listOpenEpics(repo!, readyLabel)).toContainEqual({ issue, title, labels: [readyLabel], slices: null });

        await github.setLabels(repo!, issue, { add: [runningLabel], remove: [readyLabel] });
        await github.setLabels(repo!, issue, { add: [runningLabel], remove: [readyLabel] });
        expect(await github.getIssue(repo!, issue)).toEqual({ state: 'open', labels: [runningLabel] });
        expect((await github.listOpenEpics(repo!, readyLabel)).map((epic) => epic.issue)).not.toContain(issue);

        expect(await github.getPullRequest(repo!, 999_999)).toBeNull();
        expect(await github.findPullRequest(repo!, issue)).toBeNull();
      } finally {
        if (issue !== undefined) {
          forge(['api', '-X', 'PATCH', `repos/${repo}/issues/${issue}`, '-f', 'state=closed', '-f', 'state_reason=not_planned']);
        }
        for (const label of created) forge(['api', '-X', 'DELETE', `repos/${repo}/labels/${encodeURIComponent(label)}`]);
      }
    },
    120_000,
  );
});

describe.skipIf(!enabled)('GhGitHub claims on a real repo', () => {
  test(
    'a second creation of a claim is refused, and claims are listed and deleted',
    async () => {
      const github = new GhGitHub({ profile: () => ({ kind: 'forge', agent: agent! }), cwd: () => cwd!, timeoutMs: () => 30_000 });
      const issue = randomInt(900_000_000, 1_000_000_000);
      const host = randomUUID();
      expect(await github.createClaim(repo!, issue, host)).toBe(true);
      try {
        expect(await github.createClaim(repo!, issue, randomUUID())).toBe(false);
        expect((await github.listClaims(repo!)).get(issue)).toBe(host);
        await github.deleteClaim(repo!, issue);
        await github.deleteClaim(repo!, issue);
        expect((await github.listClaims(repo!)).has(issue)).toBe(false);
      } finally {
        await github.deleteClaim(repo!, issue);
      }
    },
    120_000,
  );
});

const { CARRIER_IT_PR: pull } = process.env;
describe.skipIf(!enabled || !pull)('GhGitHub reads the review threads of a real pull request', () => {
  test(
    'the block and every thread decode, with the first line cut',
    async () => {
      const github = new GhGitHub({ profile: () => ({ kind: 'forge', agent: agent! }), cwd: () => cwd!, timeoutMs: () => 30_000 });
      const read = await github.readPullRequest(repo!, Number(pull));
      expect(read).not.toBeNull();
      expect(read!.pr.number).toBe(Number(pull));
      expect(read!.threads.length).toBeLessThanOrEqual(100);
      for (const thread of read!.threads) {
        expect(thread.id).not.toBe('');
        expect(thread.firstLine.length).toBeLessThanOrEqual(160);
        expect(thread.url).toContain('/pull/');
      }
    },
    60_000,
  );
});
