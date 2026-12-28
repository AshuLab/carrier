import { useState } from 'react';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { ExternalLinkIcon, PlusIcon } from '@/components/icons';
import { CopyLine } from '@/components/CopyLine';
import { LinkRow } from '@/components/LinkRow';
import { Row, RowGroup } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { identityKey, signersOf, type Signer, type Identity } from '../../../core/settings/identities.ts';
import type { FleetConfig } from '../../../core/settings/roles.ts';
import { useResource } from '../../useResource.ts';
import { HeaderActions } from '../header-actions.tsx';
import { useScreenTitle } from '../screen-title.ts';
import type { SettingsProps } from '../settings-props.ts';
import { FleetSettings, useProblem } from './FleetSettings.tsx';
import { SignerAvatar } from './SignerAvatar.tsx';

const locale = navigator.language;
/** What GitHub takes for a name: one that is not never goes in an address. */
const isLogin = (name: string) => /^[a-z\d](?:[a-z\d-]{0,98}[a-z\d])?$/i.test(name);

export const IdentitiesPage = (props: SettingsProps) => <FleetSettings {...props}>{(config) => <Identities {...props} config={config} />}</FleetSettings>;

const signerWords = ({ role, repo }: Signer) => {
  const name = typeof role === 'string' ? copy.rolesRole(locale, { which: role }) : role.name;
  return repo === undefined ? name : copy.identitiesRoleIn(locale, { role: name, repo });
};

function Identities({ settings, inside: [chosen], open, config }: SettingsProps & { config: FleetConfig }) {
  const { value } = useResource(settings.bots);
  const { value: setup } = useResource(settings.setup);
  const problem = useProblem(settings);
  const [isAdding, setAdding] = useState(false);
  const bots = value?.agents ?? [];
  const all: { identity: Identity; name: string; appId?: string | number | null }[] = [...bots.map(({ name, label, appId }) => ({ identity: { kind: 'forge' as const, agent: name }, name: label || name, appId })), { identity: { kind: 'gh' }, name: setup?.login ?? copy.rolesIdentityGh(locale) }];
  const one = all.find(({ identity }) => identityKey(identity) === chosen);
  const kindOf = (identity: Identity) => (identity.kind === 'gh' ? copy.rolesOwnAccount(locale) : copy.rolesIdentityForge(locale));
  useScreenTitle(one?.name, one && kindOf(one.identity));
  if (one) {
    const signers = signersOf(config, chosen!);
    return (
      <>
        {one.identity.kind === 'forge' && isLogin(one.identity.agent) && <HeaderActions><Button size="sm" variant="secondary" nativeButton={false} render={<a href={`https://github.com/apps/${one.identity.agent}`} target="_blank" rel="noreferrer noopener" />}><ExternalLinkIcon />{copy.identitiesOpenOnGitHub(locale)}</Button></HeaderActions>}
        <RowGroup>
          <Row avatar={<SignerAvatar identity={one.identity} />} title={one.name} detail={<>{kindOf(one.identity)}{one.appId != null && <> · {copy.identitiesAppId(locale, { id: String(one.appId) })}</>}</>} />
        </RowGroup>
        <RowGroup title={copy.identitiesGroupSignsAs(locale)}>
          {signers.map((signer) => <LinkRow key={signer.path + signerWords(signer)} title={signerWords(signer)} detail={signer.repo === undefined ? copy.identitiesGlobalSetting(locale) : copy.identitiesRepoSetting(locale)} open={() => open(signer.path)} />)}
          {signers.length === 0 && <p className="px-4 py-3 text-sm text-muted-foreground">{copy.identitiesNoRoleSigns(locale)}</p>}
        </RowGroup>
      </>
    );
  }
  const profiles = Object.keys(config.profiles);
  return (
    <>
      <HeaderActions><Button size="sm" variant="secondary" aria-expanded={isAdding} onClick={() => setAdding(!isAdding)}><PlusIcon />{copy.identitiesCreateBotTitle(locale)}</Button></HeaderActions>
      <RowGroup title={copy.identitiesGroupWho(locale)} note={copy.identitiesFooter(locale)}>
        {isAdding && <Row title={copy.fleetSetupBotsCardTitle(locale)} detail={copy.fleetTipCreatebots(locale)} below={<CopyLine text="agent-forge add" />} />}
        {all.map(({ identity, name }) => {
          const signers = signersOf(config, identityKey(identity));
          return <LinkRow key={identityKey(identity)} avatar={<SignerAvatar identity={identity} />} title={name} detail={kindOf(identity)} value={signers.length === 0 ? <Badge variant="secondary">{copy.identitiesNoRole(locale)}</Badge> : <span className="flex flex-wrap justify-end gap-1">{signers.map((signer) => <Badge key={signer.path + signerWords(signer)} variant="info">{signerWords(signer)}</Badge>)}</span>} open={() => open(`identities/${encodeURIComponent(identityKey(identity))}`)} />;
        })}
        {value?.registry === 'none' && <p className="px-4 py-3 text-xs text-muted-foreground">{copy.rolesNoRegistry(locale)}</p>}
        {value?.registry === 'unreadable' && <p className="px-4 py-3 text-xs text-destructive">{copy.rolesRegistryUnreadable(locale)}</p>}
      </RowGroup>
      <RowGroup title={copy.identitiesReadsAsGroup(locale)}>
        <Row title={copy.identitiesReadsAsTitle(locale)} detail={copy.identitiesReadsAsDetail(locale)} problem={problem('orchestrator')}>
          <ChoiceSelect label={copy.identitiesReadsAsTitle(locale)} value={config.orchestratorProfile === config.agents.author.profile ? '' : config.orchestratorProfile} choices={[{ value: '', words: copy.identitiesReadsAsDefault(locale) }, ...profiles.map((name) => ({ value: name, words: name }))]} choose={(name) => void settings.change('orchestrator', 'setOrchestratorProfile', { name: name || null })} />
        </Row>
      </RowGroup>
    </>
  );
}
