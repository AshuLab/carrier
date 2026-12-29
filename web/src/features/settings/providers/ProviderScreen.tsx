import { useSyncExternalStore, type ReactNode } from 'react';
import { DownloadIcon } from '@/components/icons';
import { AccountMark } from '@/components/AccountMark';
import { CopyLine } from '@/components/CopyLine';
import type { Tone } from '@/components/Dot';
import { EmptyState } from '@/components/EmptyState';
import { LinkRow } from '@/components/LinkRow';
import { Row, RowGroup } from '@/components/Rows';
import { StateWords } from '@/components/StateWords';
import { Button } from '@/components/ui/button';
import type { SessionsReplies } from '../../../../../src/client/connection/protocol.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { accountUsage, type Quota } from '../../../core/usage/quotas.ts';
import { useProblem } from '../fleet/FleetSettings.tsx';
import { useScreenTitle } from '../screen-title.ts';
import type { SettingsProps } from '../settings-props.ts';
import { accountName, accountPath, commandOf, harnesses, knowsUpdate, stateWords, usesWords, type Account, type Harness } from './account-words.ts';
import { InstallGroup } from './InstallGroup.tsx';
import { UsageMeters } from './UsageMeters.tsx';

const locale = navigator.language;
type Props = Pick<SettingsProps, 'settings' | 'open' | 'where'> & { harness: Harness; value: SessionsReplies['providers']; quotas: Quota[]; again: ReactNode };
const toneOf = ({ found, state }: Account): Tone => (found === false || state === 'signedOut' ? 'attention' : state === 'ready' ? 'good' : 'quiet');

/** A provider: its accounts, each with what it used, and its program. */
export function ProviderScreen({ settings, open, where, harness, value, quotas, again }: Props) {
  const { name: tool, variable } = harnesses[harness];
  const accounts = value.accounts.filter((one) => one.harness === harness);
  const unadded = value.unadded.find((one) => one.harness === harness);
  const { saving } = useSyncExternalStore(settings.changes.subscribe, settings.changes.state);
  const problem = useProblem(settings);
  const isMissing = accounts.length === 0 ? unadded === undefined : accounts.every(({ found }) => found === false);
  useScreenTitle(tool, accounts.length > 0 ? copy.providersAccountCount(locale, { count: accounts.length }) : copy.providersStatus(locale, { which: isMissing ? 'missing' : 'foundNotAdded' }));
  if (isMissing) return <><RowGroup><EmptyState className="min-h-64" icon={<DownloadIcon />} title={copy.providersNotInstalled(locale, { tool })} line={copy.providersNotFoundHere(locale)} /></RowGroup><InstallGroup harness={harness} />{again}</>;
  const program = accounts.find(({ found }) => found);
  return (
    <>
      {accounts.length === 0 ? (
        <RowGroup>
          <Row title={copy.providersFoundHere(locale, { tool })} detail={copy.providersNotAddedYet(locale)} problem={problem(`add ${harness}`)}>
            <Button size="sm" variant="secondary" disabled={saving.includes(`add ${harness}`)} onClick={() => void settings.change(`add ${harness}`, 'setAccounts', { accounts: [{ name: harness, harness }] })}>{copy.providersAdd(locale)}</Button>
          </Row>
        </RowGroup>
      ) : (
        <RowGroup title={copy.providersGroupAccounts(locale)} note={copy.providersAccountsFooter(locale)} below={variable && <Button size="sm" variant="secondary" title={copy.providersAnotherLogin(locale, { tool })} onClick={() => open(`providers/${harness}/+`)}>{copy.providersAddAccount(locale)}</Button>}>
          {accounts.map((one) => {
            const usage = one.state === 'signedOut' ? undefined : accountUsage(quotas, one.name);
            return <LinkRow key={one.name} icon={<AccountMark account={one} className="size-6! text-foreground" />} tone={toneOf(one)} title={accountName(one)} detail={usesWords(one)} note={variable === undefined ? undefined : one.configDir ?? copy.providersThisMacsLogin(locale)} value={usage ? <UsageMeters usage={usage} /> : <StateWords tone={toneOf(one)}>{stateWords(one)}</StateWords>} open={() => open(accountPath(one))} />;
          })}
        </RowGroup>
      )}
      <RowGroup title={copy.providersGroupDetails(locale)}>
        <Row title={copy.providersVersion(locale)} detail={program?.version ?? copy.providersNotKnown(locale)} note={program?.path} below={program && knowsUpdate(harness) && <CopyLine label={copy.providersUpdate(locale)} text={commandOf(program, 'update')} />} />
        <Row title={copy.providersUsageRow(locale)} detail={copy.providersTokensOnUsage(locale)}><Button size="sm" variant="secondary" onClick={() => where.show('usage')}>{copy.providersOpenUsage(locale)}</Button></Row>
      </RowGroup>
      {again}
    </>
  );
}
