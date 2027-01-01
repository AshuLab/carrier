import { randomUUID } from 'node:crypto';
import { and, eq, isNotNull, placeholder } from 'drizzle-orm';
import { z } from 'zod';
import type { Clock } from '../orchestration/clock.ts';
import type { AllowedHost } from './allowed-hosts.ts';
import { unreachableRefusals } from './allowed-hosts.ts';
import type { SessionsDb } from './db.ts';
import { offersShape } from './mcp/host.ts';
import type { AskHost, OtherHosts } from './other-hosts.ts';
import { RequestRefused } from './remote-host.ts';
import { ChatRefused, type OnHost } from './runner.ts';
import { createdElsewhere, type OwedWake } from './schema.ts';
import { titleOf } from './transcript.ts';
import { watchHosts } from './watch-elsewhere.ts';

/** How long one try to create on another host has: it may start the agent to check a model. Two tries stay under every MCP tool timeout. */
const CREATE_BOUND_MS = 20_000;

// the id is written into the text that wakes the creator: it takes no words of the other host's
const created = z.object({ sessionId: z.string().regex(/^[\w-]{1,100}$/), title: z.string().max(1000) });
/** The most sessions one `firstTasks` request names. */
export const MAX_FIRST_TASKS = 1000;
const firstTasks = z.object({
  sessions: z
    .array(
      z.object({
        sessionId: z.string().max(100),
        title: z.string().max(1000),
        working: z.boolean(),
        ended: z.object({ outcome: z.enum(['ok', 'failed']), answer: z.string().max(20_000) }).optional(),
        asks: z.object({ id: z.number().int(), text: z.string().max(20_000) }).optional(),
      }),
    )
    .max(MAX_FIRST_TASKS),
});
/** The reply of `firstTasks`: of each session asked for that is there, whether it works, how its first task ended once it did and what it waits for the person to approve. */
export type FirstTasks = z.infer<typeof firstTasks>;

/** A session created on another host that works there; `awaited` while its answer is watched for, so it is sure to stop being listed. */
export type CreatedElsewhere = { serverId: string; host: string; sessionId: string; title: string; awaited: boolean };

export type CreateElsewhere = { task: string; account: string; model?: string; effort?: string; project?: string; repository?: string; requestId?: string; wake?: boolean };

type Row = typeof createdElsewhere.$inferSelect;
/** What `session_create` answers for another host: the app opens the session there by the id of the server. */
export type Created = { sessionId: string; host: string; serverId: string };

/** The sessions this server's sessions created on other hosts: the creation, the row kept for each, their share of the creator's limit, and the watch for how each first task ends (ADR 0126). */
export function createElsewhere({ db, hosts, ownId, limit, workingHere, guard, clock, ended, needsYou, changed, rowsChanged }: {
  db: SessionsDb;
  hosts: OtherHosts;
  /** This server's id, made when it has none yet: the other host names the origin by it. */
  ownId: () => string;
  /** The most sessions a creator has working at once, those on this host and elsewhere together. */
  limit: number;
  workingHere: (creatorId: string) => number;
  /** Refuses a creator that may not create on another host. */
  guard: (creatorId: string) => void;
  clock: Clock;
  /** Tells the creator how a first task ended; `mark` runs in the transaction that stores what it is owed. */
  ended: (creatorId: string, end: { sessionId: string; title: string; run: false; finished: boolean; answer: string; on: OnHost }, mark: (wake: OwedWake | null) => void) => void;
  needsYou: (creatorId: string, asked: { sessionId: string; title: string; run: false; asks: string; on: OnHost }) => void;
  /** How many answers are still to come changed. */
  changed: () => void;
  /** The rows of that creator changed, which its summary shows. */
  rowsChanged: (creatorId: string) => void;
}) {
  /** The creations waiting for their reply, by creator: each holds a place. */
  const inFlight = new Map<string, number>();
  /** Those same creations by creator, host and `requestId`: a call repeated while one runs gets its answer and takes no second place. */
  const creating = new Map<string, Promise<Created>>();
  /** The creations that got no reply, by the same key: the retry that was advised is not refused at the limit, since its session may exist. */
  // shortcut: kept in memory, so after a restart such a retry needs a free place; store it if that is ever hit
  const unconfirmed = new Set<string>();
  // prepared once: the sessions list asks it of each session
  const openRowsOf = db.select().from(createdElsewhere).where(and(eq(createdElsewhere.creatorSessionId, placeholder('id')), eq(createdElsewhere.working, true))).prepare();
  const openRows = (creatorId: string) => openRowsOf.all({ id: creatorId });
  const places = (creatorId: string) => workingHere(creatorId) + openRows(creatorId).length + (inFlight.get(creatorId) ?? 0);

  const rowIs = ({ creatorSessionId, serverId, requestId }: Row) => and(eq(createdElsewhere.creatorSessionId, creatorSessionId), eq(createdElsewhere.serverId, serverId), eq(createdElsewhere.requestId, requestId));
  /** The rows whose creator is still to be told. */
  const untold = () => db.select().from(createdElsewhere).where(eq(createdElsewhere.creatorTold, false)).all();

  /** The name this server has for a host; none when the person removed it or the list cannot be read. */
  const nameOf = (serverId: string) => {
    try {
      return hosts.allowed().find((other) => other.serverId === serverId)?.name;
    } catch (error) {
      if (error instanceof ChatRefused === false) throw error;
    }
  };

  const end = (found: Row, how: { finished: boolean; answer: string; title?: string }, host?: string) => {
    ended(found.creatorSessionId, { ...how, sessionId: found.sessionId, title: titleOf(how.title || found.title), run: false, on: { serverId: found.serverId, ...(host !== undefined && { host }) } }, (wake) => db.update(createdElsewhere).set({ creatorTold: true, working: false, creatorWake: wake }).where(rowIs(found)).run());
    rowsChanged(found.creatorSessionId);
  };

  /** Asks a host how those sessions stand, and tells their creators what is new: an end, a wait for the person, or that it has the session no more. */
  const read = async (host: AllowedHost, ask: AskHost, asked: Row[]) => {
    for (let from = 0; from < asked.length; from += MAX_FIRST_TASKS) await readChunk(host, ask, asked.slice(from, from + MAX_FIRST_TASKS));
  };
  const readChunk = async (host: AllowedHost, ask: AskHost, chunk: Row[]) => {
    const { sessions } = await ask('firstTasks', firstTasks, { sessionIds: chunk.map((found) => found.sessionId) });
    for (const found of chunk) {
      // read again, with no await from here: the watch and a creator at its limit can both have asked
      const now = db.select().from(createdElsewhere).where(rowIs(found)).get();
      if (now === undefined) continue;
      const there = sessions.find((other) => other.sessionId === now.sessionId);
      if (now.working && there?.working !== true) {
        db.update(createdElsewhere).set({ working: false }).where(rowIs(now)).run();
        rowsChanged(now.creatorSessionId);
      }
      if (now.creatorTold) continue;
      if (there === undefined) end(now, { finished: false, answer: `No answer will come: the session was deleted on the host "${host.name}"` }, host.name);
      else if (there.ended !== undefined) end(now, { finished: there.ended.outcome === 'ok', answer: there.ended.answer, title: there.title }, host.name);
      else if (there.asks !== undefined && there.asks.id !== now.asked) {
        db.transaction(() => {
          db.update(createdElsewhere).set({ asked: there.asks!.id }).where(rowIs(now)).run();
          needsYou(now.creatorSessionId, { sessionId: now.sessionId, title: titleOf(there.title || now.title), run: false, asks: there.asks!.text, on: { serverId: now.serverId, host: host.name } });
        });
      }
    }
  };

  const watch = watchHosts({
    clock,
    hosts,
    waiting: () => [...new Set(untold().map((found) => found.serverId))],
    read: async (host, ask) => {
      await read(host, ask, untold().filter((found) => found.serverId === host.serverId));
      update();
    },
    gone: (serverId) => {
      for (const found of untold().filter((other) => other.serverId === serverId)) end(found, { finished: false, answer: 'No answer will come here: this server may no longer use the host that session runs on' });
      changed();
    },
  });
  /** After the rows changed: a host with nothing pending is left, one with something new is read. */
  const update = (readNow?: string) => {
    watch.sync(readNow);
    changed();
  };

  /**
   * A creator at its limit asks the hosts which of its sessions still work: the watch knows only of the ones still to be told, and not of those created with `wake: false`.
   * A host that does not answer keeps its rows; one that is no longer allowed cannot be asked, so its rows stop counting.
   */
  const settle = async (creatorId: string) => {
    const open = openRows(creatorId);
    let allowed: AllowedHost[];
    try {
      allowed = hosts.allowed();
    } catch (error) {
      if (error instanceof ChatRefused) return;
      throw error;
    }
    await Promise.all(
      [...new Set(open.map((found) => found.serverId))].map(async (serverId) => {
        const host = allowed.find((other) => other.serverId === serverId);
        if (host === undefined) {
          db.update(createdElsewhere).set({ working: false }).where(and(eq(createdElsewhere.creatorSessionId, creatorId), eq(createdElsewhere.serverId, serverId))).run();
          return rowsChanged(creatorId);
        }
        try {
          await hosts.ask(host, (ask) => read(host, ask, open.filter((found) => found.serverId === serverId)));
        } catch (error) {
          if (error instanceof ChatRefused === false) throw error;
        }
      }),
    );
    update();
  };

  return {
    /** Refuses a creator with no place left; `settle` first when it is, then check again with `checkPlace` with no await before the place is taken. */
    async settleWhenFull(creatorId: string) {
      if (places(creatorId) >= limit) await settle(creatorId);
    },

    checkPlace(creatorId: string) {
      if (places(creatorId) >= limit) throw new ChatRefused('session.createdLimit', `This session already has ${limit} sessions it created working, waiting or stuck in their preparation; create another when one of them has finished`, { limit });
    },

    /** Refuses in words a session this creator made on another host: nothing here reads or drives it. */
    refuse(creatorId: string, sessionId: string) {
      const found = db.select({ serverId: createdElsewhere.serverId }).from(createdElsewhere).where(and(eq(createdElsewhere.creatorSessionId, creatorId), eq(createdElsewhere.sessionId, sessionId))).get();
      if (found === undefined) return;
      const host = nameOf(found.serverId) ?? 'another host';
      throw new ChatRefused('session.elsewhere', `That session is on another host, "${host}": it cannot be read, written to, waited for or stopped from here; the person opens it in the app`, { host });
    },

    /** What a session's summary says of the sessions it has working elsewhere; nothing when it has none. */
    summaryOf(creatorId: string): { createdElsewhere?: CreatedElsewhere[] } {
      const listed = openRows(creatorId).flatMap(({ serverId, sessionId, title, creatorTold }) => {
        const host = nameOf(serverId);
        return host === undefined ? [] : [{ serverId, host, sessionId, title: titleOf(title), awaited: creatorTold === false }];
      });
      return listed.length === 0 ? {} : { createdElsewhere: listed };
    },

    /** The rows of a creator that is deleted, which ends its waits. */
    forget(creatorId: string) {
      db.delete(createdElsewhere).where(eq(createdElsewhere.creatorSessionId, creatorId)).run();
      update();
    },

    /** Starts watching what the rows still wait for; answers the creators with a wake still to deliver. */
    start() {
      update();
      return db.selectDistinct({ id: createdElsewhere.creatorSessionId }).from(createdElsewhere).where(isNotNull(createdElsewhere.creatorWake)).all().map(({ id }) => id);
    },
    stop: () => watch.stop(),
    sync: () => update(),
    /** How many answers are still to come. */
    waiting: () => untold().length,
    /** The wakes a creator is owed for sessions on other hosts. */
    owed: (creatorId: string) => db.select({ id: createdElsewhere.sessionId, wake: createdElsewhere.creatorWake }).from(createdElsewhere).where(and(eq(createdElsewhere.creatorSessionId, creatorId), isNotNull(createdElsewhere.creatorWake))).all(),
    /** A turn of the creator took that wake, or a notice did. */
    taken(creatorId: string, sessionId: string) {
      db.update(createdElsewhere).set({ creatorWake: null }).where(and(eq(createdElsewhere.creatorSessionId, creatorId), eq(createdElsewhere.sessionId, sessionId))).run();
    },

    create(creatorId: string, host: AllowedHost, { requestId = randomUUID(), ...args }: CreateElsewhere): Promise<Created> {
      const key = JSON.stringify([creatorId, host.serverId, requestId]);
      let running = creating.get(key);
      if (running === undefined) {
        running = this.createOnce(creatorId, host, { ...args, requestId }).finally(() => creating.delete(key));
        creating.set(key, running);
      }
      return running;
    },

    async createOnce(creatorId: string, host: AllowedHost, { requestId, wake, task, account, model, effort, project, repository }: CreateElsewhere & { requestId: string }): Promise<Created> {
      const seen = db.select({ sessionId: createdElsewhere.sessionId }).from(createdElsewhere).where(and(eq(createdElsewhere.creatorSessionId, creatorId), eq(createdElsewhere.serverId, host.serverId), eq(createdElsewhere.requestId, requestId))).get();
      if (seen !== undefined) return { sessionId: seen.sessionId, host: host.name, serverId: host.serverId };
      guard(creatorId);
      const key = JSON.stringify([creatorId, host.serverId, requestId]);
      if (unconfirmed.has(key) === false) {
        await this.settleWhenFull(creatorId);
        this.checkPlace(creatorId);
      }
      inFlight.set(creatorId, (inFlight.get(creatorId) ?? 0) + 1);
      try {
        let asked = false;
        const send = () =>
          hosts.ask(
            host,
            async (ask) => {
              if ((await ask('offers', offersShape)).createSession !== true) throw unreachableRefusals.incompatible();
              const origin = { serverId: ownId(), sessionId: creatorId };
              asked = true;
              try {
                return await ask('createSession', created, { task, account, ...(model !== undefined && { model }), ...(effort !== undefined && { effort }), ...(project !== undefined && { project }), ...(repository !== undefined && { repository }), origin, requestId });
              } catch (error) {
                if (error instanceof RequestRefused === false) throw error;
                const reason = error.message.slice(0, 4000);
                throw new ChatRefused('host.refused', reason, { host: host.name, reason });
              }
            },
            CREATE_BOUND_MS,
          );
        const nothing = (error: unknown) => {
          if (error instanceof ChatRefused === false) return error;
          // a refusal of that host says what it has; a host that cannot be used leaves the others
          const reason = error.code === 'host.refused' ? error.message : `${error.message}; host_list says which hosts can take it`;
          return new ChatRefused('host.createdNothing', `Nothing was created on "${host.name}": ${reason}`, { host: host.name, reason });
        };
        const unknown = () => new ChatRefused('host.createUnknown', `"${host.name}" did not answer after it was asked, so the session may exist there; repeat the call with requestId "${requestId}" to get it without creating a second one`, { host: host.name, requestId });
        const codeOf = (error: unknown) => (error instanceof ChatRefused ? error.code : undefined);
        const reply = await send()
          .catch((error: unknown) => {
            // a cut: the request may have arrived, and the same requestId never creates two
            if (asked && codeOf(error) === 'host.unreachable') return send();
            throw error;
          })
          .catch((error: unknown) => {
            if (asked && codeOf(error) !== 'host.refused') {
              unconfirmed.add(key);
              throw unknown();
            }
            throw nothing(error);
          });
        unconfirmed.delete(key);
        db.insert(createdElsewhere).values({ creatorSessionId: creatorId, serverId: host.serverId, requestId, sessionId: reply.sessionId, title: reply.title, creatorTold: wake === false }).onConflictDoNothing().run();
        update(host.serverId);
        rowsChanged(creatorId);
        return { sessionId: reply.sessionId, host: host.name, serverId: host.serverId };
      } finally {
        inFlight.set(creatorId, inFlight.get(creatorId)! - 1);
      }
    },
  };
}
