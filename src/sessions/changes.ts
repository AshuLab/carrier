import { createScopedLogger } from '@ashulab/universal-logger';
import type { Clock } from '../orchestration/clock.ts';

const log = createScopedLogger('sessions');

/** The least between two notices of one topic to one connection ([ADR 0076](../../docs/adr/server/0076-the-sessions-service-pushes-change-notices-and-the-client-pulls-the-state.md)). */
export const COALESCE_MS = 100;
/** The least between two `files` notices of one session to one connection: a build or a checkout touches thousands of files, and the panel reads the folder again at each notice. */
export const FILES_COALESCE_MS = 500;
/** The most sessions one connection can subscribe to. */
export const MAX_SUBSCRIBED_SESSIONS = 50;

/**
 * What the service says unprompted (no `id`, like the hello): something changed, pull it. A notice carries no data, nothing a `list` or `events` would not say to this client.
 * `rev` is the sessions list's revision, `cursor` the session's latest event cursor (the number `events` answers as `cursor`). A `session` notice can repeat a cursor: a state, an approval or
 * the streaming text changed, which `events` also answers, so a client reads on every notice and does not compare cursors.
 * An `offers` notice (ADR 0079) says that the chat agents or the accounts of this host changed: `rev` is the revision `offers` answers now, so a client that holds that one has nothing to read.
 * A `projects` notice (ADR 0081) says that the projects list changed: `rev` is the revision `listProjects` answers now, so a client that holds that one has nothing to read.
 * An `engineConfig` notice (ADR 0097) says that `engine.json` changed: `rev` is the revision `getEngineConfig` answers now, so a client that holds that one has nothing to read.
 * A `files` notice (file explorer spec) says that something under the folder of a session the connection subscribed to (`fileSessionIds`) changed, or that its turn ended, and carries nothing else.
 */
export type ChangeNotice =
  | { event: 'changed'; topic: 'sessions'; rev: number }
  | { event: 'changed'; topic: 'session'; sessionId: string; cursor: number }
  | { event: 'changed'; topic: 'offers'; rev: string }
  | { event: 'changed'; topic: 'projects'; rev: string }
  | { event: 'changed'; topic: 'engineConfig'; rev: string }
  | { event: 'changed'; topic: 'files'; sessionId: string };

/** What a connection subscribes to; it replaces everything the connection had. */
/** `fileSessionIds`: the sessions whose folder the connection is told changes of; unlike `sessionIds` it names no session to keep awake. */
export type Subscribed = { sessions: boolean; sessionIds: string[]; offers?: boolean; projects?: boolean; engineConfig?: boolean; fileSessionIds?: string[] };
/**
 * The reply of `subscribe`: the revision of the list now, the event cursor now of each subscribed session that exists and, to a connection subscribed to the projects, the revision `listProjects` answers now (`projectsRev`)
 * and, to one subscribed to the engine config, the revision `getEngineConfig` answers now (`engineConfigRev`).
 */
export type SubscribeReply = { rev: number; cursors: Record<string, number>; projectsRev?: string; engineConfigRev?: string };

/** One connection's subscriptions. */
export type Subscription = {
  /** Replaces the connection's subscriptions and answers where each topic stands now. */
  replace(next: Subscribed): SubscribeReply;
  /** The connection is gone: its subscriptions and timers go. */
  close(): void;
};

/**
 * A notice per topic and connection that goes out at once, then at most one per window: a change inside a window sets a flag, and the timer that ends the window sends one
 * more notice if the flag is set (the last change is always followed by one) and opens the next window; a quiet window closes it. Nothing is queued: a hundred changes are one flag.
 */
function gate(clock: Clock, send: () => void, window = COALESCE_MS) {
  let dirty = false;
  let cancel: (() => void) | undefined;
  const open = () => {
    cancel = clock.after(window, async () => {
      cancel = undefined;
      if (dirty === false) return;
      dirty = false;
      send();
      open();
    });
  };
  return {
    mark() {
      if (cancel !== undefined) {
        dirty = true;
        return;
      }
      send();
      open();
    },
    stop() {
      cancel?.();
      cancel = undefined;
      dirty = false;
    },
  };
}
type Gate = ReturnType<typeof gate>;

/**
 * The one place that says the sessions changed. The writers call `sessionsChanged` after a change to what `list` shows and `sessionChanged` after one to what `events` shows;
 * the hub tells each connection that subscribed, coalesced. It reads the state only to say a cursor (`cursorOf`, undefined for a session that is not there) and sends nothing for a session that is gone.
 * `watchedChanged` is told which sessions gained or lost a watcher: a watched session is named for as long as a connection is subscribed to it, so it is not closed for being idle.
 * `offersChanged` is called after a write to what `offers` shows (`providers.json`): the hub asks `offersRev` for the revision and tells the connections that subscribed to the offers only when it differs from the last it
 * knew, so a write that changes nothing the client keeps says nothing. `offersRev` never throws.
 * `watchFiles` starts watching the folder of a session (undefined when it cannot) and answers what stops it: the hub asks for it when the first connection subscribes to the session's files and stops it when the last one
 * leaves, and the watcher calls `filesChanged`, which a turn that ends calls too. A files subscription is not a session watcher: it keeps nothing awake.
 * `projectsChanged` is the same for `projects.json` (ADR 0081): it is called after every write of the file, and each connection subscribed to the projects is told only when `projectsRev` is not the revision that connection
 * was last told (in the reply of `subscribe` or in a notice), so a write that changes nothing the client reads says nothing. `projectsRev` never throws.
 * `engineConfigChanged` is the same for `engine.json` (ADR 0097), with `engineConfigRev`, which never throws.
 */
export function createChangeHub({
  clock,
  cursorOf,
  watchedChanged,
  watchFiles,
  offersRev,
  projectsRev,
  engineConfigRev,
}: {
  clock: Clock;
  cursorOf: (sessionId: string) => number | undefined;
  watchedChanged: (sessionIds: string[]) => void;
  watchFiles: (sessionId: string, changed: () => void) => (() => void) | undefined;
  offersRev: () => string;
  projectsRev: () => string;
  engineConfigRev: () => string;
}) {
  let rev = 0;
  /** The revision of the offers the last time anyone was told or asked; undefined until the first subscriber. */
  let offersSeen: string | undefined;
  /** The connections that subscribed to the offers. */
  const offerWatchers = new Set<{ gate: Gate }>();
  /** The connections that subscribed to the projects. */
  const projectWatchers = new Set<{ gate: Gate }>();
  /** The connections that subscribed to the engine config. */
  const engineConfigWatchers = new Set<{ gate: Gate }>();
  /** The connections that subscribed to the list. */
  const listWatchers = new Set<{ gate: Gate }>();
  /** For each watched session, the gate of each connection that subscribed to it. */
  const sessionWatchers = new Map<string, Set<Gate>>();
  /** For each session whose files a connection subscribed to, the gate of each such connection and what stops the watch of its folder. */
  const fileWatchers = new Map<string, { gates: Set<Gate>; stop: (() => void) | undefined }>();

  const guarded = (what: string, send: () => void) => () => {
    try {
      send();
    } catch (error) {
      log.error(`a change notice could not be sent (${what})`, error);
    }
  };

  /** Something under the folder of the session changed, or its turn ended: each connection subscribed to its files hears of it, at most once each `FILES_COALESCE_MS`. */
  const filesChanged = (sessionId: string) => {
    const watching = fileWatchers.get(sessionId);
    if (watching !== undefined) for (const gate of watching.gates) gate.mark();
  };
  const joinFiles = (sessionId: string, gate: Gate) => {
    let watching = fileWatchers.get(sessionId);
    if (watching === undefined) {
      watching = { gates: new Set(), stop: undefined };
      fileWatchers.set(sessionId, watching);
      try {
        watching.stop = watchFiles(sessionId, () => filesChanged(sessionId));
      } catch (error) {
        log.error('the folder of a session could not be watched', error, { sessionId });
      }
    }
    watching.gates.add(gate);
  };
  const leaveFiles = (sessionId: string, gate: Gate) => {
    const watching = fileWatchers.get(sessionId);
    if (watching === undefined) return;
    watching.gates.delete(gate);
    if (watching.gates.size > 0) return;
    watching.stop?.();
    fileWatchers.delete(sessionId);
  };

  return {
    /** The revision of the sessions list: it increases at every change of what `list` shows. */
    rev: () => rev,

    sessionsChanged() {
      rev++;
      for (const watcher of listWatchers) watcher.gate.mark();
    },

    sessionChanged(sessionId: string) {
      const gates = sessionWatchers.get(sessionId);
      if (gates !== undefined) for (const watching of gates) watching.mark();
    },

    watched: (sessionId: string) => sessionWatchers.has(sessionId),

    filesChanged,

    /** What `offers` shows may have changed: the connections that subscribed hear of it when the revision is not the one they were last told. */
    offersChanged() {
      const now = offersRev();
      if (now === offersSeen) return;
      offersSeen = now;
      for (const watcher of offerWatchers) watcher.gate.mark();
    },

    /** `projects.json` may have changed: each connection that subscribed hears of it when the revision is not the one it was last told. */
    projectsChanged() {
      for (const watcher of projectWatchers) watcher.gate.mark();
    },

    /** `engine.json` may have changed: each connection that subscribed hears of it when the revision is not the one it was last told. */
    engineConfigChanged() {
      for (const watcher of engineConfigWatchers) watcher.gate.mark();
    },

    /** `send` writes one notice to the connection, and says nothing once it is gone. */
    connect(send: (notice: ChangeNotice) => void): Subscription {
      const listing = { gate: gate(clock, guarded('sessions', () => send({ event: 'changed', topic: 'sessions', rev }))) };
      const offering = { gate: gate(clock, guarded('offers', () => send({ event: 'changed', topic: 'offers', rev: offersRev() }))) };
      /** The revision of the projects this connection was last told. */
      let projectsTold: string | undefined;
      const projecting = {
        gate: gate(
          clock,
          guarded('projects', () => {
            const now = projectsRev();
            if (now === projectsTold) return;
            projectsTold = now;
            send({ event: 'changed', topic: 'projects', rev: now });
          }),
        ),
      };
      /** The revision of the engine config this connection was last told. */
      let engineConfigTold: string | undefined;
      const engineConfiguring = {
        gate: gate(
          clock,
          guarded('engineConfig', () => {
            const now = engineConfigRev();
            if (now === engineConfigTold) return;
            engineConfigTold = now;
            send({ event: 'changed', topic: 'engineConfig', rev: now });
          }),
        ),
      };
      const mine = new Map<string, Gate>();
      let onList = false;
      let onOffers = false;
      let onProjects = false;
      let onEngineConfig = false;
      const files = new Map<string, Gate>();
      const replace = ({ sessions, sessionIds, offers = false, projects = false, engineConfig = false, fileSessionIds = [] }: Subscribed): SubscribeReply => {
        const nextFiles = new Set(fileSessionIds);
        for (const [sessionId, watching] of files) {
          if (nextFiles.has(sessionId)) continue;
          watching.stop();
          files.delete(sessionId);
          leaveFiles(sessionId, watching);
        }
        for (const sessionId of nextFiles) {
          if (files.has(sessionId)) continue;
          const watching = gate(clock, guarded(`files of ${sessionId}`, () => send({ event: 'changed', topic: 'files', sessionId })), FILES_COALESCE_MS);
          files.set(sessionId, watching);
          joinFiles(sessionId, watching);
        }
        if (projects && onProjects === false) projectWatchers.add(projecting);
        if (projects === false) {
          projectWatchers.delete(projecting);
          projecting.gate.stop();
        }
        onProjects = projects;
        if (engineConfig && onEngineConfig === false) engineConfigWatchers.add(engineConfiguring);
        if (engineConfig === false) {
          engineConfigWatchers.delete(engineConfiguring);
          engineConfiguring.gate.stop();
        }
        onEngineConfig = engineConfig;
        if (offers && onOffers === false) {
          offersSeen ??= offersRev();
          offerWatchers.add(offering);
        }
        if (offers === false) {
          offerWatchers.delete(offering);
          offering.gate.stop();
        }
        onOffers = offers;
        if (sessions && onList === false) listWatchers.add(listing);
        if (sessions === false) {
          listWatchers.delete(listing);
          listing.gate.stop();
        }
        onList = sessions;
        const next = new Set(sessionIds);
        const touched: string[] = [];
        for (const [sessionId, watching] of mine) {
          if (next.has(sessionId)) continue;
          watching.stop();
          mine.delete(sessionId);
          const others = sessionWatchers.get(sessionId);
          others?.delete(watching);
          if (others?.size === 0) sessionWatchers.delete(sessionId);
          touched.push(sessionId);
        }
        for (const sessionId of next) {
          if (mine.has(sessionId)) continue;
          const watching = gate(
            clock,
            guarded(`session ${sessionId}`, () => {
              const cursor = cursorOf(sessionId);
              if (cursor !== undefined) send({ event: 'changed', topic: 'session', sessionId, cursor });
            }),
          );
          mine.set(sessionId, watching);
          const others = sessionWatchers.get(sessionId) ?? new Set();
          others.add(watching);
          sessionWatchers.set(sessionId, others);
          touched.push(sessionId);
        }
        if (touched.length > 0) watchedChanged(touched);
        const cursors: Record<string, number> = {};
        for (const sessionId of next) {
          const cursor = cursorOf(sessionId);
          if (cursor !== undefined) cursors[sessionId] = cursor;
        }
        if (projects) projectsTold = projectsRev();
        if (engineConfig) engineConfigTold = engineConfigRev();
        return { rev, cursors, ...(projects && { projectsRev: projectsTold }), ...(engineConfig && { engineConfigRev: engineConfigTold }) };
      };
      return { replace, close: () => void replace({ sessions: false, sessionIds: [] }) };
    },
  };
}

export type ChangeHub = ReturnType<typeof createChangeHub>;
