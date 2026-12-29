import { BotIcon, TriangleAlertIcon } from '@/components/icons';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { StepProps } from './FleetSetupPage.tsx';
import { LeadRow } from './LeadRow.tsx';
import { rolesOf, roleWords, signerName } from './setup-words.ts';

const locale = navigator.language;

/** What each role runs on. */
export function AccountsStep({ facts, draft, setup, checkAgain, openSettings }: StepProps) {
  if (facts.accounts.length === 0) {
    return (
      <RowGroup>
        <Row icon={<TriangleAlertIcon className="text-amber-500" />} title={copy.fleetSetupProviderNoneTitle(locale)} detail={copy.fleetSetupProviderNoneDetail(locale)}>
          <Button type="button" variant="outline" size="sm" onClick={() => openSettings('providers')}>{copy.fleetSetupOpenProviders(locale)}</Button>{checkAgain}
        </Row>
      </RowGroup>
    );
  }
  return (
    <RowGroup>
      {rolesOf(draft).map((role) => (
        <Row key={role} icon={<BotIcon />} title={roleWords[role].title} detail={draft.mode === 'bots' ? copy.fleetSetupPostsAs(locale, { identity: signerName(draft.identities[role], facts) }) : roleWords[role].detail}>
          <ChoiceSelect label={roleWords[role].title} value={draft.accounts[role]} choices={facts.accounts.map(({ name, displayName }) => ({ value: name, words: displayName || name }))} choose={(name) => setup.change({ accounts: { ...draft.accounts, [role]: name } })} />
        </Row>
      ))}
      {draft.mode === 'me' && <LeadRow draft={draft} setup={setup} />}
    </RowGroup>
  );
}
