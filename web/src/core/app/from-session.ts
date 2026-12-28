import { cutQuote, tokenFor } from '../../../../src/client/message/composing.ts';
import type { SessionRow } from '../sessions/rows.ts';
import type { Hosts } from './hosts.ts';
import type { Navigation } from './navigation.ts';

type App = { hosts: Pick<Hosts, 'find'>; where: Pick<Navigation, 'chooseHost'> };

/** Writes a new session where another one works: a scratch one for a scratch session or a call, in its project or, when it has a branch of its own, in a worktree cut from it. */
export function beginFrom({ hosts, where }: App, { hostId, session: { workspace, scratch, call }, base }: SessionRow): void {
  const draft = hosts.find(hostId)?.newSession;
  if (draft === undefined) return;
  where.chooseHost(hostId);
  if (scratch || call) return draft.chooseScratch();
  void draft.chooseFolder(base, workspace.kind === 'worktree' ? workspace.branch : undefined);
}

/** Writes a new session in the project of this one, or a scratch one. */
export function beginInProject({ hosts, where }: App, { hostId, session: { scratch }, base }: SessionRow): void {
  const draft = hosts.find(hostId)?.newSession;
  if (draft === undefined) return;
  where.chooseHost(hostId);
  if (scratch) draft.chooseScratch();
  else void draft.chooseFolder(base);
}

/** The same, to ask about something it said: it is quoted, and the session is named so that the new one can read it. */
export function askApart(app: App, row: SessionRow, words: string): void {
  const draft = app.hosts.find(row.hostId)?.newSession;
  if (draft === undefined) return;
  beginFrom(app, row);
  const { id, title } = row.session;
  const token = tokenFor(title ?? id, id, draft.state().references);
  const { text } = draft.state();
  draft.setQuote(cutQuote(words));
  draft.pick({ kind: 'session', sessionId: id, token });
  if (text.includes(token) === false) draft.setText(`${token} ${text}`);
}
