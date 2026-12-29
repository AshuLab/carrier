import { ChevronRightIcon, RefreshCwIcon, SearchIcon } from '@/components/icons';
import { useState, type ReactNode } from 'react';
import { AccountMark } from '@/components/AccountMark';
import type { Tone } from '@/components/Dot';
import { EmptyState } from '@/components/EmptyState';
import { LinkRow } from '@/components/LinkRow';
import { Problem } from '@/components/Notice';
import { Row, RowGroup } from '@/components/Rows';
import { SearchField } from '@/components/SearchField';
import { StateWords } from '@/components/StateWords';
import { Button } from '@/components/ui/button';
import { Spinner } from '@/components/ui/spinner';
import type { SessionsReplies } from '../../../../../src/client/connection/protocol.ts';
import { LOCAL } from '../../../core/app/hosts.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { accountUsage, NEAR, type Quota } from '../../../core/usage/quotas.ts';
import { useResource } from '../../useResource.ts';
import type { SettingsProps } from '../settings-props.ts';
import { AccountScreen } from './AccountScreen.tsx';
import { accountName, accountPath, harnesses, knowsUpdate, stateWords, type Account, type Harness } from './account-words.ts';
import { AddAccountScreen } from './AddAccountScreen.tsx';
import { ProviderScreen } from './ProviderScreen.tsx';
import { ServerScreen, serverIcons, serverNames, serverWords } from './ServerScreen.tsx';
import { SessionTitles } from './SessionTitles.tsx';
import { UsageMeter } from './UsageMeters.tsx';

const locale = navigator.language;
type Providers = SessionsReplies['providers'];
/** As many accounts that need someone as show before the person asks for the rest. */
const MOST = 5;

/** The AI programs of this machine with their accounts, and the local models: a list, and a screen for each. */
export function ProvidersPage(props: SettingsProps) {
  const { settings, inside: [id, name], hosts } = props;
  const { value, refused } = useResource(settings.accounts);
  const { quotas } = useResource(hosts.find(LOCAL)!.usage);
  const [isLooking, setLooking] = useState(false);
  if (value === undefined) return refused ? <Problem>{copy.providersFailed(locale, { reason: refused.message })}</Problem> : <EmptyState isLoading title={copy.providersLooking(locale)} />;
  const look = () => {
    setLooking(true);
    void Promise.resolve(settings.accounts.refresh()).finally(() => setLooking(false));
  };
  const again = (
    <RowGroup>
      <Row title={copy.providersLookAgain(locale)} detail={copy.providersLookAgainDetail(locale)}><Button size="sm" variant="secondary" disabled={isLooking} onClick={look}>{isLooking ? <Spinner /> : <RefreshCwIcon />}{copy.pieceCheckAgain(locale)}</Button></Row>
    </RowGroup>
  );
  const server = value.servers.find(({ kind }) => kind === id);
  if (server) return <ServerScreen server={server} again={again} />;
  if (id !== undefined && id in harnesses) {
    const harness = id as Harness;
    const account = value.accounts.find((one) => one.harness === harness && one.name === name);
    if (name === '+') return <AddAccountScreen {...props} harness={harness} />;
    return account ? <AccountScreen key={account.name} {...props} account={account} /> : <ProviderScreen {...props} harness={harness} value={value} quotas={quotas} again={again} />;
  }
  return (
    <>
      {value.problem && <Problem>{copy.providersMismatch(locale, { problem: value.problem.message })}</Problem>}
      <Directory {...props} value={value} quotas={quotas} again={again} />
    </>
  );
}

const providerState = (mine: Account[], needing: number): [Tone, string] => {
  if (mine.every(({ found }) => found === false)) return ['quiet', copy.providersStatus(locale, { which: 'missing' })];
  if (needing > 0) return ['attention', copy.providersNeedAttention(locale, { count: needing })];
  return mine.every(({ state }) => state === 'ready') ? ['good', copy.providersAllSignedIn(locale)] : ['quiet', copy.providersStatus(locale, { which: 'unknown' })];
};

function Directory({ settings, open, value, quotas, again }: Pick<SettingsProps, 'settings' | 'open'> & { value: Providers; quotas: Quota[]; again: ReactNode }) {
  const [filter, setFilter] = useState('');
  const [isWhole, setWhole] = useState(false);
  const words = filter.trim().toLocaleLowerCase(locale);
  const has = (...texts: string[]) => texts.some((text) => text.toLocaleLowerCase(locale).includes(words));
  const near = (name: string) => accountUsage(quotas, name)?.meters.find(({ kind, meter }) => kind === 'fiveHour' && meter.solid + meter.refilling >= NEAR);
  const tools = (Object.keys(harnesses) as Harness[]).map((harness) => {
    const mine = value.accounts.filter((one) => one.harness === harness);
    return { harness, mine, isHere: knowsUpdate(harness) || mine.length > 0 || value.unadded.some((one) => one.harness === harness), needing: mine.filter(({ found, state, name }) => found && (state === 'signedOut' || near(name))), isLike: has(harness, harnesses[harness].name) };
  });
  const attention = tools.flatMap(({ needing, isLike }) => needing.filter((one) => isLike || has(one.name, accountName(one))));
  const providers = tools.filter(({ mine, isLike, isHere }) => isHere && (isLike || mine.some((one) => has(one.name, accountName(one)))));
  const servers = value.servers.filter(({ kind }) => has(kind, serverNames[kind]));
  return (
    <>
      <SearchField label={copy.providersFilter(locale)} query={filter} setQuery={setFilter} />
      {attention.length + providers.length + servers.length === 0 && <EmptyState icon={<SearchIcon />} title={copy.providersNothingMatches(locale, { filter })} />}
      {attention.length > 0 && (
        <RowGroup title={copy.providersGroupAttention(locale)}>
          {attention.slice(0, isWhole ? undefined : MOST).map((one) => {
            const five = near(one.name);
            return <LinkRow key={one.name} icon={<AccountMark account={one} className="size-6! text-foreground" />} title={accountName(one)} detail={harnesses[one.harness].name} value={one.state === 'signedOut' || five === undefined ? <StateWords tone="attention">{stateWords(one)}</StateWords> : <span className="flex w-48"><UsageMeter {...five} /></span>} open={() => open(accountPath(one))} />;
          })}
          {isWhole === false && attention.length > MOST && <Button variant="ghost" size="sm" className="m-2 self-start" onClick={() => setWhole(true)}><ChevronRightIcon />{copy.providersShowMore(locale, { count: attention.length - MOST })}</Button>}
        </RowGroup>
      )}
      {providers.length > 0 && (
        <RowGroup title={copy.providersGroupAI(locale)}>
          {providers.map(({ harness, mine, needing }) => {
            const [tone, state] = mine.length > 0 ? providerState(mine, needing.length) : (['quiet', copy.providersStatus(locale, { which: value.unadded.some((one) => one.harness === harness) ? 'foundNotAdded' : 'missing' })] as const);
            return <LinkRow key={harness} icon={<AccountMark account={{ name: harness, harness }} className="size-6! text-foreground" />} title={harnesses[harness].name} detail={copy.providersAccountCount(locale, { count: mine.length })} value={<StateWords tone={tone}>{state}</StateWords>} open={() => open(`providers/${harness}`)} />;
          })}
        </RowGroup>
      )}
      {servers.length > 0 && <RowGroup title={copy.providersGroupServers(locale)}>{servers.map((one) => <LinkRow key={one.kind} icon={serverIcons[one.kind]} title={serverNames[one.kind]} value={<StateWords tone={one.running ? 'good' : 'quiet'}>{serverWords(one)}</StateWords>} open={() => open(`providers/${one.kind}`)} />)}</RowGroup>}
      {words === '' && <SessionTitles settings={settings} value={value} />}
      {again}
    </>
  );
}
