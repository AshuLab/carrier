import { Figure } from '@/components/Bars';
import * as copy from '../../core/copy/copy.generated.ts';
import { usageFigures, type Metric } from '../../core/usage/figures.ts';
import type { UsageState } from '../../core/usage/usage.ts';
import { tokenWords } from '../chat/figures.ts';
import { money, percent, unitMoney } from './usage-words.ts';

const locale = navigator.language;
const NONE = '—';
const or = <Value,>(value: Value | undefined, words: (value: Value) => string) => (value === undefined ? NONE : words(value));

/** The eight figures of what was used, of its tokens or of what it would have cost. */
export function UsageFigures({ value, metric, days }: { value: NonNullable<UsageState['value']>; metric: Metric; days: number }) {
  const one = usageFigures(value, metric, days);
  const share = one.topModel && { share: percent(one.topModel.share) };
  const turns = copy.usageTurns(locale, { count: one.turns });
  const cache = <Figure name={copy.usageCardCacheHit(locale)} value={or(one.cacheHit, percent)} note={copy.usageLineCacheHit(locale)} />;
  const last = (
    <>
      <Figure name={copy.usageCardTopModel(locale)} value={one.topModel?.model ?? NONE} note={share && (metric === 'cost' ? copy.usageLineShareCost(locale, share) : copy.usageLineShareTokens(locale, share))} />
      <Figure name={copy.usageCardTurns(locale)} value={new Intl.NumberFormat(locale).format(one.turns)} />
    </>
  );
  return (
    <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
      {metric === 'tokens' ? (
        <>
          <Figure name={copy.usageKpiTokens(locale)} value={tokenWords(one.tokens)} note={copy.usageLineParts(locale)} />
          <Figure name={copy.usageCardFresh(locale)} value={tokenWords(one.freshInput)} note={copy.usageLineNotCached(locale)} />
          {cache}
          <Figure name={copy.usageCardOutput(locale)} value={tokenWords(one.output)} note={copy.usageMixOutput(locale)} />
          <Figure name={copy.usageCardPerTurn(locale)} value={or(one.tokensPerTurn, tokenWords)} note={turns} />
          <Figure name={copy.usageCardReasoning(locale)} value={or(one.reasoning, percent)} note={copy.usageLineOfOutput(locale)} />
          {last}
        </>
      ) : (
        <>
          <Figure name={copy.usageKpiCost(locale)} value={money(one.costUsd)} warns={one.unpriced > 0} note={one.unpriced > 0 ? copy.usageKpiUnpriced(locale, { count: one.unpriced }) : copy.usageLineEstimated(locale)} />
          <Figure name={copy.usageCardPerDay(locale)} value={unitMoney(one.costPerDay)} note={days === 1 ? copy.usageLineAverageHours(locale) : copy.usageLineAverageDays(locale, { days })} />
          <Figure name={copy.usageCardCostPerTurn(locale)} value={or(one.costPerTurn, unitMoney)} note={turns} />
          <Figure name={copy.usageCardPerMillion(locale)} value={or(one.costPerMillion, unitMoney)} note={copy.usageLineBlended(locale)} />
          {cache}
          <Figure name={copy.usageCardLocal(locale)} value={or(one.local, percent)} note={one.local ? copy.usageLineLocalTokens(locale, { tokens: tokenWords(one.local * one.tokens), cost: money(0) }) : copy.usageNoLocalModels(locale)} />
          {last}
        </>
      )}
    </div>
  );
}
