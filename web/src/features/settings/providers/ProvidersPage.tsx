import { HardDriveIcon, PlusIcon, RefreshCwIcon } from '@/components/icons';
import { useState, useSyncExternalStore } from 'react';
import { AccountMark } from '@/components/AccountMark';
import { EmptyState } from '@/components/EmptyState';
import { Problem } from '@/components/Notice';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { LinkRow } from '@/components/LinkRow';
import { Row, RowGroup } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Spinner } from '@/components/ui/spinner';
import type { SessionsReplies } from '../../../connection/protocol.ts';
import { LOCAL } from '../../../core/app/hosts.ts';
import * as copy from '../../../core/copy/copy.generated.ts';
import { accountUsage } from '../../../core/usage/quotas.ts';
import { useResource } from '../../useResource.ts';
import { useProblem } from '../fleet/FleetSettings.tsx';
import type { SettingsProps } from '../settings-props.ts';
import { AccountScreen } from './AccountScreen.tsx';
import { accountName, harnesses, stateWords, usesWords, type Harness } from './account-words.ts';
import { useSharedFolder } from './useSharedFolder.ts';
import { UsageMeters } from './UsageMeters.tsx';

const locale = navigator.language;
type Providers = SessionsReplies['providers'];
const serverNames = { lmstudio: 'LM Studio', ollama: 'Ollama' };

/** The AI programs of this machine with their accounts, and the local models. */
export function ProvidersPage(props: SettingsProps) {
  const { settings, inside: [name], open, hosts } = props;
  const { value, refused } = useResource(settings.accounts);
  const { quotas } = useResource(hosts.find(LOCAL)!.usage);
  const { saving } = useSyncExternalStore(settings.changes.subscribe, settings.changes.state);
  const [isLooking, setLooking] = useState(false);
  const [adding, setAdding] = useState<Harness>();
  const [filter, setFilter] = useState('');
  const problem = useProblem(settings);
  if (value === undefined) return refused ? <Problem>{copy.providersFailed(locale, { reason: refused.message })}</Problem> : <EmptyState isLoading title={copy.providersLooking(locale)} />;
  const account = value.accounts.find((one) => one.name === name);
  if (account) return <AccountScreen key={account.name} {...props} account={account} quotas={quotas} />;
  const attention = value.accounts.filter(({ state, found }) => state === 'signedOut' || found === false).length;
  const isLike = (words: string) => words.toLocaleLowerCase(locale).includes(filter.trim().toLocaleLowerCase(locale));
  const shown = (Object.keys(harnesses) as Harness[]).map((harness) => ({ harness, mine: value.accounts.filter((one) => one.harness === harness && [harnesses[harness].name, one.name, accountName(one)].some(isLike)) })).filter(({ harness, mine }) => mine.length > 0 || isLike(harnesses[harness].name));
  const look = () => {
    setLooking(true);
    void Promise.resolve(settings.accounts.refresh()).finally(() => setLooking(false));
  };
  return (
    <>
      <div className="flex items-center gap-2 px-1 text-sm text-muted-foreground">
        <p role="status" className="flex-1">{attention > 0 ? copy.providersNeedAttention(locale, { count: attention }) : copy.providersAllSignedIn(locale)}</p>
        <Button size="sm" variant="ghost" title={copy.providersLookAgainDetail(locale)} disabled={isLooking} onClick={look}>{isLooking ? <Spinner /> : <RefreshCwIcon />}{copy.pieceCheckAgain(locale)}</Button>
      </div>
      <Input type="search" aria-label={copy.providersFilter(locale)} placeholder={copy.providersFilter(locale)} value={filter} onChange={({ target }) => setFilter(target.value)} />
      {value.problem && <Problem>{copy.providersMismatch(locale, { problem: value.problem.message })}</Problem>}
      {shown.length === 0 && <EmptyState title={copy.providersNothingMatches(locale, { filter })} />}
      {shown.map(({ harness, mine }) => {
        const unadded = value.unadded.find((one) => one.harness === harness);
        const { name: tool } = harnesses[harness];
        return (
          <RowGroup key={harness} title={tool} action={mine.length > 0 && <Button size="sm" variant="ghost" onClick={() => setAdding(harness)}><PlusIcon />{copy.providersAddAccount(locale)}</Button>}>
            {mine.map((one) => {
              const usage = accountUsage(quotas, one.name);
              return <LinkRow key={one.name} icon={<AccountMark account={one} className="size-4!" />} title={accountName(one)} detail={usesWords(one)} value={<>{usage && <UsageMeters usage={usage} />}<Badge variant={one.state === 'signedOut' || !one.found ? 'destructive' : 'secondary'}>{stateWords(one)}</Badge></>} open={() => open(`providers/${encodeURIComponent(one.name)}`)} />;
            })}
            {mine.length === 0 && (
              <Row icon={<AccountMark account={{ name: harness, harness }} className="size-4!" />} title={unadded ? copy.providersFoundHere(locale, { tool }) : copy.providersNotInstalled(locale, { tool })} detail={unadded ? copy.providersNotAddedYet(locale) : copy.providersNotFoundHere(locale)} problem={problem(`add ${harness}`)}>
                {unadded && <Button size="sm" disabled={saving.includes(`add ${harness}`)} onClick={() => void settings.change(`add ${harness}`, 'addAccount', { account: { name: harness, harness } })}>{copy.providersAdd(locale)}</Button>}
              </Row>
            )}
            {adding === harness && <AddAccount settings={settings} hosts={hosts} harness={harness} close={() => setAdding(undefined)} />}
          </RowGroup>
        );
      })}
      {filter.trim() === '' && <LocalServers settings={settings} value={value} />}
    </>
  );
}

function AddAccount({ settings, hosts, harness, close }: Pick<SettingsProps, 'settings' | 'hosts'> & { harness: Harness; close(): void }) {
  const problem = useProblem(settings);
  const [name, setName] = useState('');
  const [folder, setFolder] = useState('');
  const shared = useSharedFolder({ settings, hosts })({ harness }, folder);
  const isRight = /^[a-z][a-z\d-]{0,39}$/.test(name);
  const { variable } = harnesses[harness];
  const add = async () => {
    const configDir = folder.trim();
    if ((await settings.change('add', 'addAccount', { account: { name, harness, ...(configDir !== '' && { configDir }) } })) !== undefined) close();
  };
  return (
    <form className="divide-y" onSubmit={(event) => {
      event.preventDefault();
      void add();
    }}>
      <Row htmlFor="account-name" title={copy.providersAddName(locale)} detail={copy.providersAddNameDetail(locale)} problem={name !== '' && !isRight ? copy.providersNameProblem(locale) : problem('add')}><Input id="account-name" autoFocus className="w-56" placeholder={copy.providersAddNamePlaceholder(locale, { harness })} value={name} onChange={({ target }) => setName(target.value)} /></Row>
      {variable && <Row htmlFor="account-folder" title={copy.providersConfigFolder(locale)} detail={<>{copy.providersAddFolderDetail(locale, { variable })}{shared && <><br />{shared}</>}</>}><Input id="account-folder" className="w-56" value={folder} onChange={({ target }) => setFolder(target.value)} placeholder={copy.providersConfigFolderPlaceholder(locale, { harness })} /></Row>}
      <div className="flex justify-end gap-2 p-3"><Button type="button" size="sm" variant="outline" onClick={close}>{copy.providersCancel(locale)}</Button><Button type="submit" size="sm" disabled={!isRight}>{copy.providersAdd(locale)}</Button></div>
    </form>
  );
}

/** The local servers and the model of theirs that titles the sessions. */
function LocalServers({ settings, value: { servers, textGenerator } }: Pick<SettingsProps, 'settings'> & { value: Providers }) {
  const problem = useProblem(settings);
  const [said, setSaid] = useState<string>();
  const models = servers.flatMap(({ kind, models: loaded }) => loaded.map((model) => ({ value: `${kind}/${model}`, words: copy.providersGeneratorInUse(locale, { model, server: serverNames[kind] }) })));
  const choose = (key: string) => {
    const [server, ...model] = key.split('/');
    void settings.change('generator', 'setTextGenerator', { choice: key === '' ? null : { server: server as keyof typeof serverNames, model: model.join('/') } });
  };
  const retitle = async () => {
    const done = await settings.regenerateTitles();
    if (done) setSaid(done.started === 0 ? copy.providersRetitleNothing(locale) : copy.providersRetitleStarted(locale, { count: done.started }));
  };
  return (
    <>
      <RowGroup title={copy.providersGroupServers(locale)} note={copy.providersModelsFooter(locale)}>
        {servers.map(({ kind, running, models: loaded }) => <Row key={kind} icon={<HardDriveIcon />} title={serverNames[kind]} detail={running ? (loaded.length > 0 ? loaded.join(', ') : copy.providersServerNoModelLine(locale, { server: serverNames[kind] })) : copy.providersServerStoppedLine(locale, { server: serverNames[kind] })}><Badge variant="outline">{running ? copy.providersServerRunning(locale, { count: loaded.length }) : copy.providersNotRunning(locale)}</Badge></Row>)}
      </RowGroup>
      <RowGroup title={copy.providersGroupGenerators(locale)} note={copy.providersGeneratorsFooter(locale)}>
        <Row title={copy.providersInUse(locale)} detail={copy.providersChooseModel(locale)} problem={problem('generator')}><ChoiceSelect label={copy.providersInUse(locale)} value={textGenerator ? `${textGenerator.kind}/${textGenerator.model}` : ''} choices={[{ value: '', words: copy.providersNotUsedChoice(locale) }, ...models]} choose={choose} /></Row>
        <Row title={copy.providersTitlesTitle(locale)} detail={said ?? copy.providersTitlesDetail(locale)} problem={problem('titles')}><Button size="sm" variant="outline" disabled={!textGenerator} onClick={() => void retitle()}>{copy.providersWriteTitles(locale)}</Button></Row>
      </RowGroup>
    </>
  );
}
