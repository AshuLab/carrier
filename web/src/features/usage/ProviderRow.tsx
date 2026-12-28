import { ChevronRightIcon, CircleAlertIcon, CircleCheckIcon, CircleXIcon, ServerIcon } from '@/components/icons';
import { Dot } from '@/components/Dot';
import { Meter } from '@/components/Meter';
import { Tile } from '@/components/Tile';
import { AccountMark } from '@/components/AccountMark';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Collapsible, CollapsibleContent, CollapsibleTrigger } from '@/components/ui/collapsible';
import { codedWords } from '../../core/copy/coded.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { Mark, ProviderUsage, Quota } from '../../core/usage/quotas.ts';
import { extraLines, percent, providerLine, providerName, resetWords, statusWords } from './usage-words.ts';

const locale = navigator.language;
const marks = {
  ok: { Icon: CircleCheckIcon, color: 'text-green-600 dark:text-green-500' }, warning: { Icon: CircleAlertIcon, color: 'text-amber-600 dark:text-amber-500' }, failure: { Icon: CircleXIcon, color: 'text-destructive' },
} satisfies Record<Mark, object>;
const servers = { lmstudio: { name: 'LM Studio', address: 'localhost:1234' }, ollama: { name: 'Ollama', address: 'localhost:11434' } };
const Stale = () => <Badge variant="warning" title={copy.usageStaleHelp(locale)}>{copy.usageStale(locale)}</Badge>;

/** A provider with what is used of its limits, of all its accounts together; it opens each account's. */
export function ProviderRow({ usage, now, checkAgain, signIn }: { usage: ProviderUsage; now: number; checkAgain(): void; /** Opens the account, with how to sign in. */ signIn(account: string): void }) {
  const { provider, mark, stale, meters, resetsAt, accounts } = usage;
  const name = provider === 'local' ? copy.usageLocalServers(locale) : providerName(provider);
  const { Icon, color } = marks[mark];
  const isAlone = accounts.length === 1 && accounts[0]!.mark === 'ok';
  return (
    <Collapsible className="group/provider">
      <CollapsibleTrigger className="group/fold flex w-full flex-wrap items-center gap-x-6 gap-y-2 px-4 py-3 text-left text-sm outline-none hover:bg-muted/50 focus-visible:ring-3 focus-visible:ring-ring/50">
        <Tile>{provider === 'local' ? <ServerIcon /> : <AccountMark account={{ name: provider, harness: provider }} className="size-4.5!" />}</Tile>
        <span className="w-32 min-w-0"><span className="block truncate font-medium">{name}</span><span className="block truncate text-xs text-muted-foreground">{providerLine(usage)}</span></span>
        {meters.map(({ kind, meter }) => (
          <span key={kind} className="flex w-32 flex-col gap-1.5 text-xs tabular-nums"><span className="flex justify-between"><span className="text-muted-foreground">{copy.usageWindowName(locale, { which: kind })}</span>{percent(meter.solid + meter.refilling)}</span><span className="flex"><Meter {...meter} /></span></span>
        ))}
        <span className="ml-auto flex items-center gap-3 text-xs text-muted-foreground">
          {stale && <Stale />}{resetWords({ resetsAt }, now)}
          <Icon role="img" aria-label={copy.usageMark(locale, { which: mark, provider: name })} className={`size-4 ${color}`} />
          <ChevronRightIcon aria-hidden className="size-4 transition-transform group-aria-expanded/fold:rotate-90" />
        </span>
      </CollapsibleTrigger>
      <CollapsibleContent>
        <div className="flex flex-col gap-4 border-t bg-muted/30 p-4">{accounts.map((account) => <Account key={account.quota.account} {...account} now={now} isAlone={isAlone} checkAgain={checkAgain} signIn={() => signIn(account.quota.account)} />)}</div>
      </CollapsibleContent>
    </Collapsible>
  );
}

function Account({ quota, mark, limits, now, isAlone, checkAgain, signIn }: ProviderUsage['accounts'][number] & { now: number; isAlone: boolean; checkAgain(): void; signIn(): void }) {
  const { provider, account, displayName, stale, status, message, aiCreditsNotice } = quota;
  const groupTitle = (group?: string) => (group === 'others' && provider !== 'agy' ? (provider === 'claude' ? copy.usageByModel : copy.usageOtherLimits)(locale) : group);
  const extras = extraLines(quota);
  return (
    <section className="flex flex-col gap-2 text-sm">
      {isAlone || (
        <header className="flex min-h-7 items-center gap-2">
          <h3 className="font-medium">{displayName ?? (provider === 'local' ? copy.usageLocalServersAccount(locale) : account)}</h3><span className="text-xs text-muted-foreground">{statusWords(quota)}</span>{stale && <Stale />}
          <span className="ml-auto flex gap-2">
            {status === 'signed_out' && provider !== 'local' && <Button size="sm" onClick={signIn}>{copy.usageSignIn(locale)}</Button>}
            {mark !== 'ok' && <Button variant="outline" size="sm" onClick={checkAgain}>{copy.usageCheckAgain(locale)}</Button>}
          </span>
        </header>
      )}
      {(status !== 'ok' || stale) && message && <p className="text-xs text-muted-foreground">{codedWords(locale, message, quota.messageCode, quota.messageParams)}</p>}
      {limits.map(({ group, windows }) => (
        <div key={group ?? ''} className="flex flex-col gap-1">
          {group && <h4 className="px-1 text-xs text-muted-foreground">{groupTitle(group)}</h4>}
          <div className="divide-y rounded-lg border bg-card">
            {windows.map(({ limit, kind, meter }) => (
              <div key={limit.id} className="grid grid-cols-[minmax(5rem,10rem)_1fr_3rem_8rem] items-center gap-3 px-3 py-2 text-xs tabular-nums">
                <span className="truncate">{kind && group !== 'others' ? copy.usageWindowName(locale, { which: kind }) : limit.label}</span><span className="flex"><Meter {...meter} /></span><span className="text-right">{percent(meter.solid + meter.refilling)}</span><span className="truncate text-muted-foreground">{resetWords(meter, now)}</span>
              </div>
            ))}
          </div>
        </div>
      ))}
      {extras.length > 0 && <div className="divide-y rounded-lg border bg-card">{extras.map(({ title, value }) => <div key={title} className="flex justify-between px-3 py-2 text-xs"><span>{title}</span><span className="text-muted-foreground tabular-nums">{value}</span></div>)}</div>}
      {aiCreditsNotice && <p className="px-1 text-xs text-muted-foreground">{aiCreditsNotice}</p>}
      {provider === 'local' && <Servers quota={quota} />}
    </section>
  );
}

const Servers = ({ quota }: { quota: Quota }) => (
  <>
    <div className="divide-y rounded-lg border bg-card">
      {quota.servers?.map(({ kind, running, models }) => (
        <div key={kind} className="flex items-center justify-between gap-3 px-3 py-2 text-xs">
          <span><span className="block font-medium">{servers[kind].name}</span><span className="text-muted-foreground">{[servers[kind].address, running && (models.length === 0 ? copy.usageNoModelLoaded(locale) : copy.usageLoaded(locale, { models: models.join(', ') }))].filter(Boolean).join(' · ')}</span></span>
          <span className="flex items-center gap-1.5 text-muted-foreground"><Dot tone={running ? 'good' : 'quiet'} />{copy.usageServerState(locale, { which: running ? 'ready' : 'stopped' })}</span>
        </div>
      ))}
    </div>
    <p className="px-1 text-xs text-muted-foreground">{copy.usageLocalCompute(locale)}</p>
  </>
);
