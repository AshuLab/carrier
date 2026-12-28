import type { ReactNode } from 'react';
import { CheckIcon, ChevronRightIcon, XIcon } from '@/components/icons';
import { Dot } from '@/components/Dot';
import { Meter, MeterWords } from '@/components/Meter';
import { SectionLabel } from '@/components/Rows';
import { AccountMark } from '@/components/AccountMark';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Collapsible, CollapsibleContent, CollapsibleTrigger } from '@/components/ui/collapsible';
import { codedWords } from '../../../../src/client/copy/coded.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { Mark, ProviderUsage, Quota } from '../../core/usage/quotas.ts';
import { ProviderTile } from './ProviderTile.tsx';
import { extraLines, providerLine, providerName, resetWords, statusWords } from './usage-words.ts';

const locale = navigator.language;
const marks = {
  ok: { sign: <CheckIcon />, color: 'bg-green-500' }, warning: { sign: '!', color: 'bg-yellow-500' }, failure: { sign: <XIcon />, color: 'bg-orange-500' },
} satisfies Record<Mark, object>;
const servers = { lmstudio: { name: 'LM Studio', address: 'localhost:1234' }, ollama: { name: 'Ollama', address: 'localhost:11434' } };
const Stale = () => <Badge variant="warning" title={copy.usageStaleHelp(locale)}>{copy.usageStale(locale)}</Badge>;

/** The rows of an account under one heading, on a panel of their own. */
const Panel = ({ children }: { children: ReactNode }) => <div className="divide-y rounded-lg bg-foreground/5 px-3 text-xs *:py-2.5">{children}</div>;
const quiet = 'text-[0.6875rem] text-muted-foreground';

/** A provider with what is used of its limits, of all its accounts together; it opens each account's. */
export function ProviderRow({ usage, now, checkAgain, signIn }: { usage: ProviderUsage; now: number; checkAgain(): void; /** Opens the account, with how to sign in. */ signIn(account: string): void }) {
  const { provider, mark, stale, meters, resetsAt, accounts } = usage;
  const name = provider === 'local' ? copy.usageLocalServers(locale) : providerName(provider);
  const { sign, color } = marks[mark];
  const isAlone = accounts.length === 1 && accounts[0]!.mark === 'ok';
  return (
    <Collapsible className="group/provider">
      <CollapsibleTrigger className="group/fold flex min-h-11.5 w-full flex-wrap items-center gap-x-3 gap-y-2 px-4 py-3 text-left outline-none focus-visible:ring-3 focus-visible:ring-ring/50">
        <ProviderTile provider={provider} />
        <span className="w-37 min-w-0"><span className="block truncate text-[0.8125rem] leading-4 font-semibold">{name}</span><span className={`block truncate ${quiet}`}>{providerLine(usage)}</span></span>
        {meters.map(({ kind, meter }) => (
          <span key={kind} className="flex w-32.5 flex-col gap-1"><span className="flex items-center justify-between"><span className={quiet}>{copy.usageWindowName(locale, { which: kind })}</span><MeterWords used={meter.solid + meter.refilling} /></span><span className="flex"><Meter {...meter} /></span></span>
        ))}
        <span className={`ml-auto flex items-center gap-3 ${quiet}`}>
          {stale && <Stale />}{resetWords({ resetsAt }, now)}
          <span role="img" aria-label={copy.usageMark(locale, { which: mark, provider: name })} className={`flex size-4 items-center justify-center rounded-full text-[0.6875rem] font-bold text-white [&_svg]:size-2.5 [&_svg]:stroke-3 ${color}`}>{sign}</span>
          <span aria-hidden className="flex size-6 items-center justify-center rounded-full bg-foreground/8 group-hover/fold:bg-foreground/12"><ChevronRightIcon className="size-3 transition-transform group-aria-expanded/fold:rotate-90" /></span>
        </span>
      </CollapsibleTrigger>
      <CollapsibleContent>
        <div className="flex flex-col gap-0.5 pr-4 pb-2 pl-12.5 max-md:pl-4">{accounts.map((account) => <Account key={account.quota.account} {...account} now={now} isAlone={isAlone} checkAgain={checkAgain} signIn={() => signIn(account.quota.account)} />)}</div>
      </CollapsibleContent>
    </Collapsible>
  );
}

function Account({ quota, mark, limits, now, isAlone, checkAgain, signIn }: ProviderUsage['accounts'][number] & { now: number; isAlone: boolean; checkAgain(): void; signIn(): void }) {
  const { provider, account, displayName, stale, status, message, aiCreditsNotice } = quota;
  const groupTitle = (group?: string) => (group === 'others' && provider !== 'agy' ? (provider === 'claude' ? copy.usageByModel : copy.usageOtherLimits)(locale) : group);
  const extras = extraLines(quota);
  return (
    <section className="flex flex-col gap-3.5 py-2">
      {isAlone || (
        <header className="flex items-center gap-2">
          {provider !== 'local' && <AccountMark account={{ name: account, harness: provider }} />}<h3 className="text-xs font-semibold">{displayName ?? (provider === 'local' ? copy.usageLocalServersAccount(locale) : account)}</h3><span className={quiet}>{statusWords(quota)}</span>{stale && <Stale />}
          <span className="ml-auto flex gap-2">
            {status === 'signed_out' && provider !== 'local' && <Button variant="secondary" size="sm" onClick={signIn}>{copy.usageSignIn(locale)}</Button>}
            {mark !== 'ok' && <Button variant="secondary" size="sm" onClick={checkAgain}>{copy.usageCheckAgain(locale)}</Button>}
          </span>
        </header>
      )}
      {(status !== 'ok' || stale) && message && <p className={quiet}>{codedWords(locale, message, quota.messageCode, quota.messageParams)}</p>}
      {limits.map(({ group, windows }) => (
        <div key={group ?? ''} className="flex flex-col gap-1.5">
          {group && <SectionLabel as="h4" className="pl-1">{groupTitle(group)}</SectionLabel>}
          <Panel>
            {windows.map(({ limit, kind, meter }) => (
              <div key={limit.id} className="grid grid-cols-[5.625rem_minmax(3rem,22.5rem)_2.75rem_minmax(0,7.5rem)] items-center gap-3.5">
                <span className="truncate">{kind && group !== 'others' ? copy.usageWindowName(locale, { which: kind }) : limit.label}</span><span className="flex"><Meter {...meter} /></span><MeterWords used={meter.solid + meter.refilling} className="text-right" /><span className={`truncate ${quiet}`}>{resetWords(meter, now)}</span>
              </div>
            ))}
          </Panel>
        </div>
      ))}
      {extras.length > 0 && <Panel>{extras.map(({ title, value }) => <div key={title} className="flex justify-between"><span>{title}</span><span className="text-muted-foreground tabular-nums">{value}</span></div>)}</Panel>}
      {aiCreditsNotice && <p className={`px-1 ${quiet}`}>{aiCreditsNotice}</p>}
      {provider === 'local' && <Servers quota={quota} />}
    </section>
  );
}

const Servers = ({ quota }: { quota: Quota }) => (
  <>
    <Panel>
      {quota.servers?.map(({ kind, running, models }) => (
        <div key={kind} className="flex items-center gap-3">
          <ProviderTile provider="local" /><span className="min-w-0 flex-1"><span className="block font-medium">{servers[kind].name}</span><span className={quiet}>{[servers[kind].address, running && (models.length === 0 ? copy.usageNoModelLoaded(locale) : copy.usageLoaded(locale, { models: models.join(', ') }))].filter(Boolean).join(' · ')}</span></span>
          <span className={`flex items-center gap-1.5 ${quiet}`}><Dot tone={running ? 'good' : 'quiet'} />{copy.usageServerState(locale, { which: running ? 'ready' : 'stopped' })}</span>
        </div>
      ))}
    </Panel>
    <p className={`px-1 ${quiet}`}>{copy.usageLocalCompute(locale)}</p>
  </>
);
