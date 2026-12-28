import type { TextParams } from '../../../../src/client/connection/protocol.ts';
import type { PreferenceName, Preferences } from '../../../../src/client/preferences/preferences.ts';

// What the person is told, when they are not looking: something to do, or to know to do the next thing (docs/macos/notifications.md). A notice says what happened, never words.

export type EpicRef = { repo: string; issue: number };
export type SessionRef = { hostId: string; sessionId: string };

export type Notice =
  | { kind: 'epicNeedsYou'; epic: EpicRef; reason: { words: string; code?: string; params?: TextParams } | null }
  | { kind: 'epicReady'; epic: EpicRef; prNumber: number | null }
  | { kind: 'problem'; what: 'fleet'; text: string }
  | { kind: 'problem'; what: 'repo'; repo: string; text: string | null }
  | { kind: 'problem'; what: 'stopped' }
  /** `child` is a session it started, which waits. */
  | { kind: 'chatNeedsAttention'; session: SessionRef; title: string | null; child: boolean }
  | { kind: 'chatFailed'; session: SessionRef; title: string | null; why: 'preparation' | 'turn' }
  | { kind: 'chatDone'; session: SessionRef; title: string | null }
  /** Many of one host at once. */
  | { kind: 'chatNeedsAttention' | 'chatDone'; several: number; hostId: string };
export type NoticeKind = Notice['kind'];

type Switch = { [Name in PreferenceName]: Preferences[Name] extends boolean ? Name : never }[PreferenceName];
/** The switch of each kind, and whether it is said again while it stands. */
export const noticeKinds: Record<NoticeKind, { switch: Switch; reminds: boolean }> = {
  epicNeedsYou: { switch: 'notify.needsYou', reminds: true },
  epicReady: { switch: 'notify.readyForTest', reminds: false },
  problem: { switch: 'notify.problem', reminds: false },
  chatNeedsAttention: { switch: 'notify.chatNeedsAttention', reminds: true },
  chatFailed: { switch: 'notify.chatFailed', reminds: false },
  chatDone: { switch: 'notify.chatDone', reminds: false },
};

/** Something that waits for the person now: counted, and said again when its kind reminds. `key` is the same while it stands. */
export type Waiting = { key: string; weight: number; notice?: Notice };
/** What a source makes of the last thing it saw. `keeping` are the beginnings of the keys that may still wait, of a host that does not answer. */
export type Reading = { news: Notice[]; waiting: Waiting[]; keeping?: string[] };
