import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { QuotaChoice, QuotaStop } from '../../../core/fleet/epics/quota.ts';
import { untilWords, type Times } from '../time-words.ts';

const locale = navigator.language;
type Named = (account: string) => string;

export function quotaTitle({ account, backAt, isBack }: QuotaStop, named: Named, times: Times): string {
  const name = account === undefined ? copy.epicsQuotaProvider(locale) : named(account);
  if (backAt === undefined) return copy.epicsQuotaTitleNoTime(locale, { name });
  return isBack ? copy.epicsQuotaTitleBack(locale, { name }) : copy.epicsQuotaTitle(locale, { name, until: untilWords(backAt, times) });
}
export function choiceWords(choice: QuotaChoice, { account, backAt, isBack }: QuotaStop, named: Named, times: Times): { title: string; detail: string } {
  if (choice.do === 'move') return { title: copy.epicsQuotaGoOn(locale, { name: named(choice.to) }), detail: copy.epicsQuotaGoOnDetail(locale) };
  if (isBack === false) return { title: copy.epicsQuotaWait(locale, { until: untilWords(backAt!, times) }), detail: copy.epicsQuotaWaitDetail(locale) };
  return { title: copy.epicsQuotaGoOnSame(locale, { name: account === undefined ? copy.epicsQuotaProvider(locale) : named(account) }), detail: copy.epicsQuotaGoOnSameDetail(locale) };
}
