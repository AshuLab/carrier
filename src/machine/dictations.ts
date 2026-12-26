import { randomUUID } from 'node:crypto';
import { appendFileSync, readFileSync } from 'node:fs';
import { z } from 'zod';
import { privateFolder, writePrivate } from '../config/private-file.ts';
import { MachineRefused } from './refused.ts';
import { dictation } from './requests.ts';

const entry = z.object({ id: z.uuid(), ...dictation.shape });
export type DictationEntry = z.infer<typeof entry>;
const count = z.object({ day: z.string(), hour: z.number(), model: z.string(), dictations: z.number(), words: z.number(), seconds: z.number(), longest: z.number() });
/** What was dictated in one hour of one day with one model; `longest` is of one dictation, in seconds. The day is the person's, so that a change of time zone moves none. */
export type DictationCount = z.infer<typeof count>;

const wordsIn = (text: string) => text.split(/\s+/).filter(Boolean).length;
const two = (number: number) => String(number).padStart(2, '0');

function textOf(path: string): string | undefined {
  try {
    return readFileSync(path, 'utf8');
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code === 'ENOENT') return undefined;
    throw error;
  }
}

/** What was dictated, one line for each, and its counters apart from it (ADR 0031): deleting a text or keeping none changes no counter. */
export function dictationsFile(paths: { history: string; statistics: string }) {
  /** A line that cannot be read, cut by a crash say, is left out, and goes when a delete writes the file again. */
  const entries = (): DictationEntry[] =>
    (textOf(paths.history) ?? '').split('\n').flatMap((line) => {
      try {
        return [entry.parse(JSON.parse(line))];
      } catch {
        return [];
      }
    });
  const counts = (): DictationCount[] => {
    const text = textOf(paths.statistics);
    if (text === undefined) return [];
    try {
      return z.array(count).parse(JSON.parse(text));
    } catch {
      throw new MachineRefused(`${paths.statistics} cannot be read. Correct it, or delete it to start again`, 'dictation.statisticsInvalid', { path: paths.statistics });
    }
  };
  const add = ({ started, text, model, audio }: Omit<DictationEntry, 'id'>) => {
    const at = new Date(started);
    const [day, hour] = [`${at.getFullYear()}-${two(at.getMonth() + 1)}-${two(at.getDate())}`, at.getHours()];
    const all = counts();
    const same = all.find((one) => one.day === day && one.hour === hour && one.model === model);
    const before = same ?? { day, hour, model, dictations: 0, words: 0, seconds: 0, longest: 0 };
    const now = { ...before, dictations: before.dictations + 1, words: before.words + wordsIn(text), seconds: before.seconds + audio, longest: Math.max(before.longest, audio) };
    writePrivate(paths.statistics, JSON.stringify([...all.filter((one) => one !== same), now]));
  };
  return {
    /** The newest first. */
    read: () => ({ entries: entries().sort((a, b) => Date.parse(b.started) - Date.parse(a.started)), counts: counts() }),
    /** One with no words is nothing, and only one whose text was used is counted. */
    record: ({ dictation, keep }: { dictation: Omit<DictationEntry, 'id'>; keep: boolean }): void => {
      if (wordsIn(dictation.text) === 0) return;
      if (keep) {
        privateFolder(paths.history);
        const cut = /[^\n]$/.test(textOf(paths.history) ?? ''); // a crash left half a line
        appendFileSync(paths.history, `${cut ? '\n' : ''}${JSON.stringify({ id: randomUUID(), ...dictation })}\n`, { mode: 0o600 });
      }
      if (dictation.outcome === 'pasted') add(dictation);
    },
    remove: (id: string): void => {
      const all = entries();
      if (all.some((one) => one.id === id)) writePrivate(paths.history, all.filter((one) => one.id !== id).map((one) => `${JSON.stringify(one)}\n`).join(''));
    },
    resetStatistics: () => writePrivate(paths.statistics, '[]'),
  };
}
export type DictationsFile = ReturnType<typeof dictationsFile>;
