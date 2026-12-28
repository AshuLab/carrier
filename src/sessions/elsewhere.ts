import { randomUUID } from 'node:crypto';
import { and, eq, inArray } from 'drizzle-orm';
import { z } from 'zod';
import type { AllowedHost } from './allowed-hosts.ts';
import { unreachableRefusals } from './allowed-hosts.ts';
import type { SessionsDb } from './db.ts';
import { offersShape } from './mcp/host.ts';
import type { OtherHosts } from './other-hosts.ts';
import { RequestRefused } from './remote-host.ts';
import { ChatRefused } from './runner.ts';
import { createdElsewhere } from './schema.ts';

/** How long one try to create on another host has: it may start the agent to check a model. Two tries stay under every MCP tool timeout. */
const CREATE_BOUND_MS = 20_000;

const created = z.object({ sessionId: z.string().min(1).max(100), title: z.string().max(1000) });
const listed = z.object({ sessions: z.array(z.object({ id: z.string().max(100), state: z.string().max(100), preparation: z.string().max(100).nullable() })) });

export type CreateElsewhere = { task: string; account: string; model?: string; effort?: string; project?: string; repository?: string; requestId?: string; wake?: boolean };

/** The sessions this server's sessions created on other hosts: the creation, the row kept for each, and their share of the creator's limit (ADR 0120). */
export function createElsewhere({ db, hosts, ownId, limit, workingHere, guard }: {
  db: SessionsDb;
  hosts: OtherHosts;
  /** This server's id, made when it has none yet: the other host names the origin by it. */
  ownId: () => string;
  /** The most sessions a creator has working at once, those on this host and elsewhere together. */
  limit: number;
  workingHere: (creatorId: string) => number;
  /** Refuses a creator that may not create on another host. */
  guard: (creatorId: string) => void;
}) {
  /** The creations waiting for their reply, by creator: each holds a place. */
  const inFlight = new Map<string, number>();
  /** Those same creations by creator, host and `requestId`: a call repeated while one runs gets its answer and takes no second place. */
  const creating = new Map<string, Promise<{ sessionId: string; host: string }>>();
  const openRows = (creatorId: string) => db.select().from(createdElsewhere).where(and(eq(createdElsewhere.creatorSessionId, creatorId), eq(createdElsewhere.working, true))).all();
  const places = (creatorId: string) => workingHere(creatorId) + openRows(creatorId).length + (inFlight.get(creatorId) ?? 0);

  /**
   * Nothing watches the other hosts, so a creator at its limit asks them which of its sessions still work, and closes the rows of the ones that do not.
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
        let busy = new Set<string>();
        if (host !== undefined) {
          try {
            const { sessions } = await hosts.ask(host, (ask) => ask('list', listed));
            busy = new Set(sessions.filter((found) => found.state !== 'idle' || found.preparation !== null).map((found) => found.id));
          } catch (error) {
            if (error instanceof ChatRefused) return;
            throw error;
          }
        }
        const done = open.filter((found) => found.serverId === serverId && busy.has(found.sessionId) === false).map((found) => found.sessionId);
        if (done.length > 0) db.update(createdElsewhere).set({ working: false }).where(and(eq(createdElsewhere.serverId, serverId), inArray(createdElsewhere.sessionId, done))).run();
      }),
    );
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
      let host = 'another host';
      try {
        host = hosts.allowed().find((other) => other.serverId === found.serverId)?.name ?? host;
      } catch (error) {
        if (error instanceof ChatRefused === false) throw error;
      }
      throw new ChatRefused('session.elsewhere', `That session is on another host, "${host}": it cannot be read, written to, waited for or stopped from here; the person opens it in the app`, { host });
    },

    /** The rows of a creator that is deleted. */
    forget(creatorId: string) {
      db.delete(createdElsewhere).where(eq(createdElsewhere.creatorSessionId, creatorId)).run();
    },

    create(creatorId: string, host: AllowedHost, { requestId = randomUUID(), ...args }: CreateElsewhere): Promise<{ sessionId: string; host: string }> {
      const key = JSON.stringify([creatorId, host.serverId, requestId]);
      let running = creating.get(key);
      if (running === undefined) {
        running = this.createOnce(creatorId, host, { ...args, requestId }).finally(() => creating.delete(key));
        creating.set(key, running);
      }
      return running;
    },

    async createOnce(creatorId: string, host: AllowedHost, { requestId, wake, task, account, model, effort, project, repository }: CreateElsewhere & { requestId: string }): Promise<{ sessionId: string; host: string }> {
      const seen = db.select({ sessionId: createdElsewhere.sessionId }).from(createdElsewhere).where(and(eq(createdElsewhere.creatorSessionId, creatorId), eq(createdElsewhere.serverId, host.serverId), eq(createdElsewhere.requestId, requestId))).get();
      if (seen !== undefined) return { sessionId: seen.sessionId, host: host.name };
      guard(creatorId);
      await this.settleWhenFull(creatorId);
      this.checkPlace(creatorId);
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
            throw asked && codeOf(error) !== 'host.refused' ? unknown() : nothing(error);
          });
        db.insert(createdElsewhere).values({ creatorSessionId: creatorId, serverId: host.serverId, requestId, sessionId: reply.sessionId, title: reply.title, creatorTold: wake === false }).onConflictDoNothing().run();
        return { sessionId: reply.sessionId, host: host.name };
      } finally {
        inFlight.set(creatorId, inFlight.get(creatorId)! - 1);
      }
    },
  };
}
