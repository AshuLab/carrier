import { useState } from 'react';
import { tokenMix, usageFigures, usageRecords, heaviestPlaces, totalTokens, type Metric } from '../../core/usage/figures.ts';
import { checkPrice, type PriceDraft } from '../../core/usage/price.ts';
import { providerUsage } from '../../core/usage/quotas.ts';
import { isFiltering, type UsageFilter, type UsageStore } from '../../core/usage/usage.ts';
import { useResource } from '../useResource.ts';

const percent = (share: number | undefined) => (share === undefined ? '—' : `${Math.round(share * 100)}%`);
const used = (meter: { solid: number; refilling: number }) => percent(meter.solid + meter.refilling) + ' used';

/** With no design yet: what each account used of its limits, and what was used. */
export function UsagePage({ usage }: { usage: UsageStore }) {
  const { filter, value, quotas, loading, problem } = useResource(usage);
  const [metric, setMetric] = useState<Metric>('tokens');
  const days = filter.days ?? 30;
  return (
    <section>
      <h1>Usage</h1>
      <button disabled={loading} onClick={() => void usage.checkAgain()}>Check again</button>
      {problem && <p role="alert">{problem.message}</p>}
      <ul>
        {providerUsage(quotas, Date.now()).map(({ provider, mark, meters, resetsAt, accounts }) => (
          <li key={provider}>
            <button aria-pressed={filter.provider === provider} onClick={() => void usage.toggleProvider(provider)}>{provider}</button> {mark}{' '}
            {meters.map(({ kind, meter }) => `${kind} ${used(meter)}`).join(', ')}{' '}
            {resetsAt && `resets ${new Date(resetsAt).toLocaleString()}`}
            <ul>
              {accounts.map(({ quota, limits }) => (
                <li key={quota.account}>
                  {quota.displayName ?? quota.account}: {quota.status}{' '}
                  {limits.flatMap(({ windows }) => windows).map(({ limit, meter }) => `${limit.label} ${used(meter)}`).join(', ')}
                </li>
              ))}
            </ul>
          </li>
        ))}
      </ul>
      <button onClick={() => setMetric(metric === 'cost' ? 'tokens' : 'cost')}>{metric}</button>
      {([1, 7, 14, 30, 90] as const).map((one) => <button key={one} aria-pressed={one === days} onClick={() => void usage.filter({ days: one })}>{one}d</button>)}
      <select aria-label="Source" value={filter.source ?? 'all'} onChange={({ target }) => void usage.filter({ source: target.value as UsageFilter['source'] })}>
        {(['all', 'epic', 'chat', 'external'] as const).map((one) => <option key={one}>{one}</option>)}
      </select>
      <input type="search" aria-label="Search models and workspaces" value={filter.search ?? ''} onChange={({ target }) => void usage.filter({ search: target.value })} />
      {isFiltering(filter) && <button onClick={() => void usage.clearFilters()}>Clear filters</button>}
      {value && value.summary.turns === 0 && <p>Nothing used.</p>}
      {value && value.summary.turns > 0 && (
        <>
          <pre>{JSON.stringify({ figures: usageFigures(value, metric, days), mix: tokenMix(value), records: usageRecords(value) }, null, 1)}</pre>
          <ul>
            {value.byModel.map((model) => (
              <li key={`${model.provider}/${model.model}`}>
                {model.model}: {totalTokens(model)} · {model.costStatus} ${model.costUsd.toFixed(2)} {(model.costStatus === 'unpriced' || model.overridden) && <PriceForm usage={usage} model={model.model} catalog={value.catalogModels} />}
              </li>
            ))}
          </ul>
          <ul>{heaviestPlaces(value).slice(0, 10).map((place) => <li key={`${place.source}/${place.workspace}`}>{place.workspace} ({place.source}): {totalTokens(place)}</li>)}</ul>
        </>
      )}
    </section>
  );
}

function PriceForm({ usage, model, catalog }: { usage: UsageStore; model: string; catalog: string[] }) {
  const [draft, setDraft] = useState<PriceDraft>({ action: 'local' });
  const checked = checkPrice(model, draft, catalog);
  const { problems } = useResource({ ...usage.changes, start: () => {}, stop: () => {} });
  return (
    <form
      onSubmit={(event) => {
        event.preventDefault();
        if ('price' in checked) void usage.override(checked.price);
      }}
    >
      <select aria-label="Price" value={draft.action} onChange={(event) => setDraft({ action: event.target.value as PriceDraft['action'] })}>
        {(['local', 'alias', 'custom', 'clear'] as const).map((one) => <option key={one}>{one}</option>)}
      </select>
      {(draft.action === 'alias' ? (['aliasTo'] as const) : draft.action === 'custom' ? (['inputPerMillionUsd', 'cachedInputPerMillionUsd', 'cacheWritePerMillionUsd', 'outputPerMillionUsd'] as const) : []).map((field) => (
        <label key={field}>{field} <input value={draft[field] ?? ''} onChange={(event) => setDraft({ ...draft, [field]: event.target.value })} /> {'problems' in checked && checked.problems[field]}</label>
      ))}
      <button disabled={'problems' in checked}>Save</button>
      {problems[model] && <p role="alert">{problems[model].message}</p>}
    </form>
  );
}
