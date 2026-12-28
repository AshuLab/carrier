import { ChartNoAxesColumnIcon, RefreshCwIcon } from '@/components/icons';
import { EmptyState } from '@/components/EmptyState';
import { Problem } from '@/components/Notice';
import { RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import type { Navigation } from '../../core/app/navigation.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { providerUsage } from '../../core/usage/quotas.ts';
import type { UsageStore } from '../../core/usage/usage.ts';
import { PageHeader } from '../shell/PageHeader.tsx';
import { useResource } from '../useResource.ts';
import { Consumption } from './Consumption.tsx';
import { ProviderRow } from './ProviderRow.tsx';

const locale = navigator.language;

/** What each account used of its limits, and under it what was used. */
export function UsagePage({ usage, where }: { usage: UsageStore; where: Navigation }) {
  const state = useResource(usage);
  const { quotas, loading, problem } = state;
  const now = Date.now();
  const checkAgain = () => void usage.checkAgain();
  return (
    <>
      <PageHeader where={where} title={copy.sidebarUsage(locale)} subtitle={copy.epicsPanelUsageSubtitle(locale)}>
        <Button variant="ghost" size="sm" title={copy.epicsToolbarCheckUsageHelp(locale)} disabled={loading} onClick={checkAgain}><RefreshCwIcon className={loading ? 'animate-spin motion-reduce:animate-none' : ''} />{copy.usageCheckAgain(locale)}</Button>
      </PageHeader>
      <div className="min-h-0 flex-1 overflow-y-auto">
        <div className="flex w-full flex-col gap-4 px-8 py-4.5 max-md:px-4">
          {problem && <Problem>{problem.message}</Problem>}
          {quotas.length > 0 && <RowGroup className="overflow-hidden">{providerUsage(quotas, now).map((one) => <ProviderRow key={one.provider} usage={one} now={now} checkAgain={checkAgain} signIn={(account) => where.settings.show(`providers/${one.provider}/${encodeURIComponent(account)}`)} />)}</RowGroup>}
          {quotas.length === 0 && problem === undefined && (state.value === undefined
            ? <EmptyState isLoading title={copy.usageLoadingTitle(locale)} line={copy.usageLoadingLine(locale)} />
            : <EmptyState icon={<ChartNoAxesColumnIcon />} title={copy.usageNoAccountsTitle(locale)} line={copy.usageNoAccountsLine(locale)} />)}
          {state.value && <Consumption usage={usage} filter={state.filter} value={state.value} />}
        </div>
      </div>
    </>
  );
}
