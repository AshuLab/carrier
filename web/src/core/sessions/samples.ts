import type { SessionRow } from './rows.ts';
import type { ListedSession } from '../../../../src/client/sessions/sessions.ts';

/** Rows of sessions that do not exist, to see how the real ones will look: one that was seen, one that ended and one that waits. */
export function sampleRows(hostId: string, [seen, ended, waits]: [string, string, string], now: number): SessionRow[] {
  const base = '/preview/carrier';
  const url = 'https://github.com/AshuLab/carrier/pull/412';
  const row = (id: string, title: string, minutes: number, status: SessionRow['status'], over: Partial<ListedSession> = {}): SessionRow => {
    const lastActiveAt = now - minutes * 60_000;
    const session = {
      id, title, agent: 'claude', harness: 'claude', folder: '/preview/tree', workspace: { kind: 'worktree', base, branch: 'fix/login-flake' }, providers: ['claude', 'codex'], pr: null, diff: null, background: [], pinned: false, scratch: false, archived: false, lastActiveAt, ...over,
    } as unknown as ListedSession; // a row draws no more of it
    return { hostId, answers: true, session, status, snoozed: false, base, project: 'carrier', sortedAt: lastActiveAt };
  };
  return [
    row('seen', seen, 11, 'idle', { diff: { added: 12, removed: 3 } }),
    row('ended', ended, 3, 'unread', { diff: { added: 86, removed: 12 }, pr: { repo: 'AshuLab/carrier', number: 412, url, state: 'open', checks: 'passing' } }),
    row('waits', waits, 26, 'needsYou'),
  ];
}
