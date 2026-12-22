import { existsSync, mkdirSync, mkdtempSync, rmSync, utimesSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, describe, expect, it } from 'vitest';
import { sessionsPlacesOf } from '../config/places.ts';
import { sweepPending } from './attachments.ts';
import { openSessionsDatabase } from './db.ts';
import { FakeChatRunner, FakeGit } from './fake.ts';
import { createSessions } from './sessions.ts';

const tempDirs: string[] = [];
const originalHome = process.env.CARRIER_HOME;

function makeTempEnv() {
  const dir = mkdtempSync(join(tmpdir(), 'carrier-drafts-test-'));
  tempDirs.push(dir);
  process.env.CARRIER_HOME = dir;
  const project = join(dir, 'repo');
  mkdirSync(project, { recursive: true });
  const db = openSessionsDatabase(join(dir, 'sessions.db'));
  let now = 1_700_000_000_000;
  const clock = {
    now: () => now,
    advance: (ms: number) => {
      now += ms;
    },
    after: () => () => {},
  };
  const runner = new FakeChatRunner();
  const git = new FakeGit();
  const sessions = createSessions({
    db,
    agents: () => [{ name: 'claude', account: 'claude', harness: 'claude', command: 'claude' }],
    clock,
    runners: { claude: runner },
    env: process.env,
    git,
    projects: {
      cloneRepo: () => {
        throw new Error('unused');
      },
      repoFolder: () => project,
      stepOf: () => 'clone',
    },
    binaryFound: () => true,
    ages: () => ({ archiveAfterDays: 15, deleteAfterDays: 30 }),
    onLiveChange: () => {},
  });
  return { dir, project, db, clock, runner, sessions };
}

function writePendingFile(home: string, id: string, name: string) {
  const folder = join(sessionsPlacesOf(home).pending, id);
  mkdirSync(folder, { recursive: true });
  const path = join(folder, name);
  writeFileSync(path, 'hello');
  return { id, name, path, size: 5 };
}

afterEach(() => {
  process.env.CARRIER_HOME = originalHome;
  while (tempDirs.length > 0) rmSync(tempDirs.pop()!, { recursive: true, force: true });
});

describe('session drafts and new session drafts', () => {
  it('stores, updates with last-write-wins, returns in list, and clears on send or archive', async () => {
    const { project, clock, sessions } = makeTempEnv();
    const opened = await sessions.open({ agent: 'claude', folder: project });
    const sessionId = opened.session.id;

    expect(sessions.list({}).sessions[0]?.draft).toBeNull();

    // Save draft with text
    sessions.setDraft({ sessionId, draft: { text: 'wip reply', updatedAt: 2000 } });
    expect(sessions.list({}).sessions[0]?.draft).toEqual({ text: 'wip reply', updatedAt: 2000 });

    // Older write is ignored (last-write-wins)
    sessions.setDraft({ sessionId, draft: { text: 'stale reply', updatedAt: 1000 } });
    expect(sessions.list({}).sessions[0]?.draft?.text).toBe('wip reply');

    // Sending clears the draft automatically
    await sessions.send({ sessionId, text: 'actual message' });
    expect(sessions.list({}).sessions[0]?.draft).toBeNull();
    await sessions.interrupt({ sessionId });

    // Save again, then archive clears it
    clock.advance(5000);
    sessions.setDraft({ sessionId, draft: { text: 'another unsent', updatedAt: clock.now() } });
    expect(sessions.list({}).sessions[0]?.draft?.text).toBe('another unsent');
    await sessions.archive({ sessionId, archived: true });
    expect(sessions.list({ archived: true }).sessions[0]?.draft).toBeNull();
  });

  it('stores multiple new session drafts, orders newest first, deletes empty on save, and deletes explicitly', () => {
    const { sessions } = makeTempEnv();

    const first = sessions.saveNewDraft({
      text: 'First draft',
      plan: { workspaceKind: 'scratch', agent: 'claude' },
      updatedAt: 1000,
    });
    const second = sessions.saveNewDraft({
      text: 'Second draft',
      plan: { workspaceKind: 'folder', folder: '/tmp/repo', worktree: true, branch: 'main', agent: 'claude' },
      updatedAt: 2000,
    });

    const listed = sessions.list({});
    expect(listed.newDrafts.map((d) => d.id)).toEqual([second.draft!.id, first.draft!.id]);
    expect(sessions.list({ archived: true }).newDrafts).toEqual([]);

    // Updating existing draftId in place
    sessions.saveNewDraft({
      draftId: first.draft!.id,
      text: 'First draft edited',
      plan: { workspaceKind: 'scratch', agent: 'claude' },
      updatedAt: 3000,
    });
    expect(sessions.list({}).newDrafts.map((d) => d.text)).toEqual(['First draft edited', 'Second draft']);

    // Saving empty text & no files removes the draft
    const cleared = sessions.saveNewDraft({
      draftId: second.draft!.id,
      text: '   ',
      plan: { workspaceKind: 'scratch' },
    });
    expect(cleared.draft).toBeNull();
    expect(sessions.list({}).newDrafts).toHaveLength(1);

    // Explicit delete
    sessions.deleteNewDraft({ draftId: first.draft!.id });
    expect(sessions.list({}).newDrafts).toEqual([]);
  });

  it('spares draft pending attachments from sweepPending and removes them when the draft is discarded', () => {
    const { dir, sessions } = makeTempEnv();
    const kept = writePendingFile(dir, 'att_keep', 'spec.png');
    const orphan = writePendingFile(dir, 'att_orphan', 'old.png');
    const twoDaysAgo = new Date(Date.now() - 2 * 24 * 60 * 60 * 1000);
    utimesSync(join(sessionsPlacesOf(dir).pending, 'att_keep'), twoDaysAgo, twoDaysAgo);
    utimesSync(join(sessionsPlacesOf(dir).pending, 'att_orphan'), twoDaysAgo, twoDaysAgo);

    const saved = sessions.saveNewDraft({
      text: '',
      files: [kept],
      plan: { workspaceKind: 'scratch' },
    });

    // Sweep removes orphan but keeps att_keep because it is referenced by a draft
    sweepPending(Date.now(), dir, sessions.draftAttachmentIds());
    expect(existsSync(kept.path)).toBe(true);
    expect(existsSync(orphan.path)).toBe(false);

    // Deleting the draft leaves att_keep intact for Undo until the next sweepPending cleans it up
    sessions.deleteNewDraft({ draftId: saved.draft!.id });
    expect(existsSync(kept.path)).toBe(true);
    sweepPending(Date.now(), dir, sessions.draftAttachmentIds());
    expect(existsSync(kept.path)).toBe(false);
  });
});
