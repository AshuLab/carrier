import { and, asc, count, eq, inArray, max, notInArray } from 'drizzle-orm';
import type { EffectiveRepoConfig } from '../config/resolve.ts';
import type { Db } from '../storage/db.ts';
import { epics } from '../storage/schema.ts';

type Tx = Parameters<Parameters<Db['transaction']>[0]>[0];

// The queue is first in, first out: by when the epic entered it, then by id (see `queueOrder`).
export const queueOrder = [asc(epics.queuedAt), asc(epics.id)];

// Where an epic entering the queue (new, resumed or requeued) stands: after every epic already in it, so two never tie even when the clock gives the same millisecond.
// Read and used in the same transaction as the write that queues the epic.
export function queuePosition(tx: Db | Tx, now: number) {
  const last = tx.select({ at: max(epics.queuedAt) }).from(epics).where(eq(epics.status, 'queued')).get()?.at;
  return last === null || last === undefined ? now : Math.max(now, last + 1);
}

// Atomic: the check of free slots, the pick of the oldest queued epic and the move to `running`
// happen in one write transaction, so two connections to the same file can never reserve the
// same epic or exceed the limit. Only queued epics are picked, so a running one is never reserved again.
// No wait for a choice: the epic starts at once, each role on its configured option.
export function reserve(db: Db, { maxConcurrent, now, repos, except = [] }: { maxConcurrent: number; now: number; repos: EffectiveRepoConfig[]; except?: number[] }) {
  return db.transaction(
    (tx) => {
      const running = tx.select({ n: count() }).from(epics).where(eq(epics.status, 'running')).get()!.n;
      if (running >= maxConcurrent) return null;
      const next = tx
        .select()
        .from(epics)
        .where(and(eq(epics.status, 'queued'), inArray(epics.repo, repos.map((r) => r.name)), notInArray(epics.id, except)))
        .orderBy(...queueOrder)
        .get();
      if (!next) return null;
      const config = repos.find((r) => r.name === next.repo)!;
      return tx
        .update(epics)
        .set({
          status: 'running', startedAt: now, config, labelPending: true,
          authorOption: config.agents.author.option ?? null, reviewerOption: config.agents.reviewer.option ?? null,
        })
        .where(eq(epics.id, next.id))
        .returning()
        .get();
    },
    { behavior: 'immediate' },
  );
}
