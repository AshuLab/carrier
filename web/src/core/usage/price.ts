import type { SessionsRequest } from '../../../../src/client/connection/protocol.ts';

type Override = Omit<Extract<SessionsRequest, { cmd: 'usageOverride' }>, 'id' | 'cmd'>;
export type PriceField = 'aliasTo' | 'inputPerMillionUsd' | 'cachedInputPerMillionUsd' | 'cacheWritePerMillionUsd' | 'outputPerMillionUsd';
/** What is typed to say what a model costs. */
export type PriceDraft = { action: Override['action'] } & Partial<Record<PriceField, string>>;
export type PriceProblem = 'missing' | 'notInCatalog' | 'notANumber' | 'negative' | 'tooHigh';
const HIGHEST = 10_000;
const rates = { inputPerMillionUsd: true, cachedInputPerMillionUsd: false, cacheWritePerMillionUsd: false, outputPerMillionUsd: true };

/** The price that was typed, or what is wrong with each field. */
export function checkPrice(model: string, draft: PriceDraft, catalog: string[]): { price: Override } | { problems: Partial<Record<PriceField, PriceProblem>> } {
  if (draft.action === 'local' || draft.action === 'clear') return { price: { model, action: draft.action } as Override };
  if (draft.action === 'alias') {
    const aliasTo = draft.aliasTo?.trim() ?? '';
    return catalog.includes(aliasTo) ? { price: { model, action: 'alias', aliasTo } as Override } : { problems: { aliasTo: aliasTo === '' ? 'missing' : 'notInCatalog' } };
  }
  const problems: Partial<Record<PriceField, PriceProblem>> = {};
  const read: Partial<Record<PriceField, number>> = {};
  for (const [field, required] of Object.entries(rates) as [keyof typeof rates, boolean][]) {
    const typed = draft[field]?.trim() ?? '';
    const value = Number(typed);
    if (typed === '') {
      if (required) problems[field] = 'missing';
    } else if (Number.isFinite(value) === false) problems[field] = 'notANumber';
    else if (value < 0) problems[field] = 'negative';
    else if (value > HIGHEST) problems[field] = 'tooHigh';
    else read[field] = value;
  }
  return Object.keys(problems).length > 0 ? { problems } : { price: { model, action: 'custom', ...read } as Override };
}
