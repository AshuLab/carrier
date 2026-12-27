import { and, desc, eq, isNull } from 'drizzle-orm';
import { index, integer, sqliteTable, text } from 'drizzle-orm/sqlite-core';
import type { Db } from './db.ts';
import { epics } from './schema.ts';

/** What a person says when they resume a stopped epic (ADR 0116). */
export type Answer = { text?: string; option?: string; files?: string[] };

export const answers = sqliteTable('answers', {
  id: integer().primaryKey({ autoIncrement: true }),
  epicId: integer().notNull().references(() => epics.id),
  at: integer().notNull(),
  stage: text({ enum: ['triage', 'refine', 'ship', 'review', 'fix', 'lead'] }).notNull(), // the stage the resume goes to
  round: integer(),
  text: text(),
  option: text(), // the title of the option chosen
  files: text({ mode: 'json' }).$type<string[]>().notNull(), // the engine's own copies, absolute
  executionId: text(), // the execution that asked; null when the stage stopped before it had one
  slot: text(), // its review slot; null for the author
  doneAt: integer(), // when the run that received it ended, or the epic moved past its stage; null while still to be handed over
}, (table) => [index('answers_epic').on(table.epicId)]);

/** The answer still to be handed to a run: the newest one not done. */
export const pendingAnswer = (db: Pick<Db, 'select'>, epicId: number) =>
  db.select().from(answers).where(and(eq(answers.epicId, epicId), isNull(answers.doneAt))).orderBy(desc(answers.id)).limit(1).get();

export const closeAnswers = (db: Pick<Db, 'update'>, epicId: number, now: number) => {
  db.update(answers).set({ doneAt: now }).where(and(eq(answers.epicId, epicId), isNull(answers.doneAt))).run();
};
