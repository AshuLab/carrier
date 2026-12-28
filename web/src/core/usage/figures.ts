import type { SessionsReplies } from '../../../../src/client/connection/protocol.ts';

// What was used, in numbers. A figure is undefined when there is nothing to work it out from; how each is written is the page's.

type Usage = Pick<SessionsReplies['usage'], 'summary' | 'daily' | 'byModel' | 'byWorkspace'>;
type Row = Usage['summary'];
export type Metric = 'tokens' | 'cost';

export const totalTokens = ({ tokens }: Pick<Row, 'tokens'>) => tokens.input + tokens.cachedInput + tokens.cacheWrite + tokens.output;
export const valueOf = (row: Pick<Row, 'tokens' | 'costUsd'>, metric: Metric) => (metric === 'cost' ? row.costUsd : totalTokens(row));
const ratio = (part: number, whole: number) => (whole > 0 ? part / whole : undefined);
const sum = (values: number[]) => values.reduce((all, value) => all + value, 0);
const most = <Item>(items: Item[], value: (item: Item) => number): Item | undefined => items.reduce<Item | undefined>((best, item) => (best === undefined || value(item) > value(best) ? item : best), undefined);

export function usageFigures({ summary, byModel }: Usage, metric: Metric, days: number) {
  const { tokens, turns, costUsd } = summary;
  const total = totalTokens(summary);
  const top = most(byModel, (row) => valueOf(row, metric));
  const share = top && ratio(valueOf(top, metric), valueOf(summary, metric));
  return {
    tokens: total,
    costUsd,
    /** Models whose price is not known: their cost is missing, not zero. */
    unpriced: byModel.filter(({ costStatus }) => costStatus === 'unpriced').length,
    turns,
    freshInput: tokens.input + tokens.cacheWrite,
    output: tokens.output,
    cacheHit: ratio(tokens.cachedInput, tokens.input + tokens.cachedInput + tokens.cacheWrite),
    reasoning: ratio(tokens.reasoning, tokens.output),
    tokensPerTurn: ratio(total, turns),
    costPerTurn: ratio(costUsd, turns),
    costPerDay: costUsd / Math.max(days, 1),
    costPerMillion: ratio(costUsd * 1_000_000, total),
    local: ratio(sum(byModel.filter(({ costStatus }) => costStatus === 'local').map(totalTokens)), total),
    topModel: top !== undefined && share !== undefined && share > 0 ? { model: top.model, share } : undefined,
  };
}

/** Where the tokens went; reasoning is a part of the output. */
export function tokenMix({ summary }: Usage) {
  const { input, cachedInput, cacheWrite, output, reasoning } = summary.tokens;
  const all = totalTokens(summary);
  const part = (kind: 'freshInput' | 'cacheRead' | 'cacheWrite' | 'output', tokens: number) => ({ kind, tokens, share: ratio(tokens, all) ?? 0 });
  return { parts: [part('freshInput', input), part('cacheRead', cachedInput), part('cacheWrite', cacheWrite), part('output', output)], reasoning };
}

/** The best days, or hours when the usage is of the last 24, and the place that spent the most. */
export function usageRecords({ daily, byWorkspace }: Usage) {
  const used = daily.filter(({ turns }) => turns > 0);
  const spent = [...Map.groupBy(byWorkspace, ({ workspace }) => workspace)].map(([workspace, rows]) => ({ workspace, costUsd: sum(rows.map(({ costUsd }) => costUsd)) }));
  const spender = most(spent, ({ costUsd }) => costUsd);
  let [run, streak] = [0, 0];
  for (const { turns } of daily.toSorted((a, b) => a.date.localeCompare(b.date))) {
    run = turns > 0 ? run + 1 : 0;
    streak = Math.max(streak, run);
  }
  const busiest = most(used, totalTokens);
  const costliest = most(used, ({ costUsd }) => costUsd);
  return {
    hourly: daily.some(({ date }) => date.includes('T')),
    busiest: busiest && { date: busiest.date, tokens: totalTokens(busiest) },
    costliest: costliest && { date: costliest.date, costUsd: costliest.costUsd },
    spender: spender !== undefined && spender.costUsd > 0 ? spender : undefined,
    streak,
  };
}

/** The places, the ones that used the most tokens first. */
export const heaviestPlaces = ({ byWorkspace }: Usage) => byWorkspace.toSorted((a, b) => totalTokens(b) - totalTokens(a) || b.costUsd - a.costUsd);
