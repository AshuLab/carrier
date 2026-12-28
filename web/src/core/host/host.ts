import type { ChangeNotice, SessionsRequest } from '../../connection/protocol.ts';
import type { OpenTransport } from '../../connection/transport.ts';
import { serviceLink } from '../base/link.ts';

export type { HostStatus } from '../base/link.ts';

/** What a host says that it changed: one of its lists, a session's conversation or the files of a session's folder. */
export type Topic = 'sessions' | 'offers' | 'projects' | 'engineConfig' | `session:${string}` | `files:${string}`;

/** What the service answers at once, among it all that an agent waits for; the rest can take seconds (its accounts, a clone, the folder of a session) and would hold these back. An upload belongs to its connection. */
const quick: ReadonlySet<string> = new Set<SessionsRequest['cmd']>([
  'subscribe', 'list', 'events', 'offers', 'hostInfo', 'getSessionsSettings',
  'answer', 'interrupt', 'stopTask', 'seen', 'pin', 'snooze', 'rename', 'setDraft', 'saveNewDraft', 'deleteNewDraft', 'endedWork', 'clearWork',
  'beginAttachment', 'putAttachmentChunk', 'finishAttachment', 'discardAttachment',
]);

const topicOf = (notice: ChangeNotice): Topic => ('sessionId' in notice ? `${notice.topic}:${notice.sessionId}` : notice.topic);

/**
 * The connection to a host's sessions service. It tells each follower of a topic to read: when it begins, at each change the service announces, and after each reconnection,
 * since what happened meanwhile was not announced.
 */
export function hostConnection(open: OpenTransport, retryMs = 2000) {
  const followers = new Map<Topic, Set<() => void>>();
  const idsOf = (kind: 'session:' | 'files:') => [...followers.keys()].flatMap((topic) => (topic.startsWith(kind) ? [topic.slice(kind.length)] : []));

  const link = serviceLink('sessions', open, {
    retryMs,
    quick,
    ready: () => {
      announce();
      for (const read of [...followers.values()].flatMap((readers) => [...readers])) read();
    },
    changed: (notice) => {
      for (const read of [...(followers.get(topicOf(notice)) ?? [])]) read();
    },
  });
  const connected = () => link.state().status === 'connected';
  /** Says the whole set of what is followed, which replaces the one the service had. */
  const announce = () => {
    if (connected() === false) return;
    const lists = { sessions: followers.has('sessions'), offers: followers.has('offers'), projects: followers.has('projects'), engineConfig: followers.has('engineConfig') };
    link.ask('subscribe', { ...lists, sessionIds: idsOf('session:'), fileSessionIds: idsOf('files:') }).catch(() => {}); // a connection that ended says so by itself
  };

  return {
    ...link,
    follow: (topic: Topic, read: () => void) => {
      const readers = followers.get(topic) ?? new Set();
      followers.set(topic, readers.add(read));
      announce();
      if (connected()) read();
      return () => {
        readers.delete(read);
        if (readers.size === 0 && followers.get(topic) === readers) followers.delete(topic);
        announce();
      };
    },
  };
}
export type HostConnection = ReturnType<typeof hostConnection>;
