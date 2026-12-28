import { useState, useSyncExternalStore } from 'react';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { Problem } from '@/components/Notice';
import { Segmented } from '@/components/Segmented';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { checkPrice, type PriceDraft, type PriceField, type PriceProblem } from '../../core/usage/price.ts';
import type { UsageStore } from '../../core/usage/usage.ts';

const locale = navigator.language;
const HIGHEST = 10_000;
const problemWords: Record<PriceProblem, string> = { missing: copy.usageErrorRequired(locale), notInCatalog: copy.usageErrorNotCatalog(locale), notANumber: copy.usageErrorNumber(locale), negative: copy.usageErrorNegative(locale), tooHigh: copy.usageErrorMax(locale, { max: HIGHEST }) };
const rates: { field: PriceField; words: string; isRequired: boolean }[] = [
  { field: 'inputPerMillionUsd', words: copy.usageMapInput(locale), isRequired: true }, { field: 'cachedInputPerMillionUsd', words: copy.usageMapCachedRead(locale), isRequired: false },
  { field: 'cacheWritePerMillionUsd', words: copy.usageMapCacheWrite(locale), isRequired: false }, { field: 'outputPerMillionUsd', words: copy.usageMapOutput(locale), isRequired: true },
];

/** Says what a model costs: nothing, what another one does, or rates of its own. */
export function PriceDialog({ usage, model, isOverridden, catalog, close }: { usage: UsageStore; model: string; isOverridden: boolean; catalog: string[]; close(): void }) {
  const [draft, setDraft] = useState<PriceDraft>({ action: 'local' });
  const [isTried, setTried] = useState(false);
  const { saving, problems: refusals } = useSyncExternalStore(usage.changes.subscribe, usage.changes.state);
  const checked = checkPrice(model, draft, catalog);
  const problems = isTried && 'problems' in checked ? checked.problems : {};
  const isSaving = saving.includes(model);
  const save = async () => {
    setTried(true);
    if ('price' in checked === false) return;
    await usage.override(checked.price);
    if (usage.changes.state().problems[model] === undefined) close();
  };
  const problem = (field: PriceField) => problems[field] && <p role="alert" className="text-xs text-destructive">{problemWords[problems[field]]}</p>;
  const actions = [
    { value: 'local' as const, words: copy.usageMapLocal(locale) }, { value: 'alias' as const, words: copy.usageMapCatalog(locale) }, { value: 'custom' as const, words: copy.usageMapCustom(locale) },
    ...(isOverridden ? [{ value: 'clear' as const, words: copy.usageMapClear(locale) }] : []),
  ];
  return (
    <Dialog open onOpenChange={(isOpen) => isOpen || close()}>
      <DialogContent className="sm:max-w-lg">
        <form className="flex flex-col gap-4" onSubmit={(event) => {
          event.preventDefault();
          void save();
        }}>
          <DialogHeader><DialogTitle>{copy.usageMapTitle(locale, { model })}</DialogTitle><DialogDescription>{copy.usageMapLine(locale)}</DialogDescription></DialogHeader>
          <Segmented label={copy.usageMapPrice(locale)} value={draft.action} choices={actions} choose={(action) => {
            setDraft({ ...draft, action });
            setTried(false);
          }} />
          {draft.action === 'local' && <p className="text-sm text-muted-foreground">{copy.usageMapLocalDetail(locale)}</p>}
          {draft.action === 'clear' && <p className="text-sm text-muted-foreground">{copy.usageMapClearDetail(locale)}</p>}
          {draft.action === 'alias' && <div className="flex flex-col gap-1.5 text-sm"><span className="text-muted-foreground">{copy.usageMapAliasLead(locale)}</span><ChoiceSelect label={copy.usageMapCatalog(locale)} className="w-full" empty={copy.usageErrorChoose(locale)} value={draft.aliasTo} choices={catalog.map((one) => ({ value: one, words: one }))} choose={(aliasTo) => setDraft({ ...draft, aliasTo })} />{problem('aliasTo')}</div>}
          {draft.action === 'custom' && (
            <div className="flex flex-col gap-2 text-sm">
              <span className="text-muted-foreground">{copy.usageMapPerMillion(locale)}</span>
              {rates.map(({ field, words, isRequired }) => (
                <div key={field} className="grid grid-cols-[8rem_1fr] items-center gap-x-3"><span>{words}</span><Input inputMode="decimal" aria-label={copy.usageMapRateLabel(locale, { rate: words })} aria-invalid={problems[field] !== undefined || undefined} placeholder={isRequired ? copy.usageMapRequired(locale) : copy.usageMapOptional(locale)} value={draft[field] ?? ''} onChange={({ target }) => setDraft({ ...draft, [field]: target.value })} /><span className="col-start-2">{problem(field)}</span></div>
              ))}
            </div>
          )}
          {refusals[model] && <Problem>{refusals[model].message}</Problem>}
          <DialogFooter><Button type="button" variant="outline" disabled={isSaving} onClick={close}>{copy.usageMapCancel(locale)}</Button><Button type="submit" disabled={isSaving}>{copy.usageMapSave(locale)}</Button></DialogFooter>
        </form>
      </DialogContent>
    </Dialog>
  );
}
