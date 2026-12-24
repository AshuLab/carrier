import { callerResults } from '../storage/caller-results.ts';
import type { Db } from '../storage/db.ts';
import type { CallerResult, ParseOutcome, TriageResult } from './caller-result.ts';

type Tx = Parameters<Parameters<Db['transaction']>[0]>[0];

/**
 * Stores a parsed result (one that did not parse is given back as it is) and runs `transition` in one transaction: if `transition` throws,
 * neither is kept. Importing the same executionId again changes nothing and skips `transition`.
 */
export function importResult<Result extends CallerResult | TriageResult>(
  db: Db,
  parsed: ParseOutcome<Result>,
  transition: (tx: Tx, result: Result) => void,
): ParseOutcome<Result> & { duplicate?: true } {
  if (!parsed.ok) return parsed;
  return db.transaction((tx) => {
    const { result } = parsed;
    const inserted = tx
      .insert(callerResults)
      .values({ executionId: result.executionId, outcome: result.outcome, result: JSON.stringify(result) })
      .onConflictDoNothing()
      .run();
    if (inserted.changes === 0) return { ...parsed, duplicate: true as const };
    transition(tx, result);
    return parsed;
  });
}
