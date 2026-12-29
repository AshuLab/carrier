import { useEffect, useState, useSyncExternalStore } from 'react';
import { ChevronRightIcon } from '@/components/icons';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import { SaveField } from '@/components/SaveField';
import { LOCAL } from '../../../core/app/hosts.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { identityAt, identityKey, type Identity } from '../../../core/settings/identities.ts';
import { roleEfforts } from '../../../core/settings/roles.ts';
import { useResource } from '../../useResource.ts';
import { accountChoices } from '../agent-choices.tsx';
import { ModelChoice, type Chosen } from '../ModelChoice.tsx';
import type { SettingsProps } from '../settings-props.ts';
import { useAgentOptions, type AgentModel } from '../../useAgentOptions.ts';

const locale = navigator.language;
type Reads = Pick<SettingsProps, 'settings' | 'hosts'>;

/** The identities a role can have, with their names. */
export function useIdentities({ settings }: Pick<Reads, 'settings'>) {
  const { value } = useResource(settings.bots);
  const { value: setup } = useResource(settings.setup);
  return [...(value?.agents ?? []).map(({ name, label }) => ({ value: `bot:${name}`, words: label || name })), { value: 'gh', words: setup?.login ?? copy.rolesIdentityGh(locale) }];
}

export function IdentityRow({ settings, identity, only, problem, choose, open }: Pick<Reads, 'settings'> & { identity: Identity | undefined; only?: Identity[]; problem?: string; choose(identity: Identity): void; /** Goes to the page of the identity. */ open?(path: string): void }) {
  const all = useIdentities({ settings });
  const key = identity && identityKey(identity);
  const offered = all.filter(({ value }) => only === undefined || only.some((one) => identityKey(one) === value));
  const choices = identity?.kind === 'forge' && offered.every(({ value }) => value !== key) ? [{ value: key!, words: identity.agent }, ...offered] : offered;
  return (
    <Row title={copy.rolesIdentity(locale)} detail={identity?.kind === 'forge' ? copy.rolesIdentityForge(locale) : identity ? copy.rolesOwnAccount(locale) : copy.watchingIdentityDetail(locale)} problem={problem}>
      <ChoiceSelect label={copy.rolesIdentity(locale)} value={key} empty={copy.rolesChoose(locale)} choices={choices} choose={(next) => choose(identityAt(next))} />
      {open && key && <Button size="icon-sm" variant="ghost" aria-label={copy.identitiesOpenIdentity(locale)} title={copy.identitiesOpenIdentity(locale)} onClick={() => open(`identities/${encodeURIComponent(key)}`)}><ChevronRightIcon /></Button>}
    </Row>
  );
}

/** The models Fleet can run with an account. Antigravity's are its own list: a role names the level inside the model. */
export function useRoleModels({ settings, hosts }: Reads, account: string | undefined): { models: AgentModel[]; efforts: string[] } {
  const { connection, catalog } = hosts.find(LOCAL)!;
  const { offers } = useSyncExternalStore(catalog.subscribe, catalog.state);
  const harness = offers?.accounts.find(({ name }) => name === account)?.harness;
  const isAgy = harness === 'agy';
  const agent = isAgy ? undefined : offers?.agents.find((one) => one.account === account)?.name;
  const options = useAgentOptions(connection, agent);
  const [agy, setAgy] = useState<AgentModel[]>([]);
  useEffect(() => {
    if (isAgy) settings.models('agy').then(({ models }) => setAgy(models), () => {}); // the saved one stays on screen
  }, [settings, isAgy]);
  if (isAgy) return { models: agy, efforts: [] };
  return { models: options.find(({ id }) => id === 'model')?.values ?? [], efforts: roleEfforts };
}

export function useOffers({ hosts }: Pick<Reads, 'hosts'>) {
  const { catalog } = hosts.find(LOCAL)!;
  const { offers } = useSyncExternalStore(catalog.subscribe, catalog.state);
  return offers;
}
export const useAccounts = (reads: Pick<Reads, 'hosts'>) => accountChoices(useOffers(reads));

type ModelRowProps = Reads & { title: string; detail: string; value: Chosen; problem?: string; /** The words of following something else, which lets it be left empty. */ follows?: string; noModel?: string; noEffort?: string; save(next: Chosen): void };
/** A new account waits for its model: the one before is not of it. With `noModel` an account can go alone. */
export function ModelRow({ title, detail, value, problem, follows, noModel, noEffort = copy.sessionsSettingsEffortOwn(locale), save, ...reads }: ModelRowProps) {
  const [draft, setDraft] = useState<Chosen>();
  useEffect(() => setDraft(undefined), [value.agent, value.model, value.effort]);
  const shown = draft ?? value;
  const { models, efforts } = useRoleModels(reads, shown.agent);
  const choose = (next: Chosen) => {
    const isWhole = next.agent === undefined || next.model !== undefined || noModel !== undefined;
    setDraft(isWhole ? undefined : next);
    if (isWhole) save(next);
  };
  return (
    <Row title={title} detail={detail} problem={problem}>
      <ModelChoice label={title} value={shown} agents={useAccounts(reads)} models={models} efforts={efforts} noAgent={follows} noModel={noModel} noEffort={noEffort} choose={choose} />
    </Row>
  );
}

/** Who the agent says it is. */
export function PersonaRows({ name, prompt, problem, save, follows }: { name?: string; prompt?: string; problem?: string; save(persona: { name: string; prompt: string }): void; /** What it is with neither. */ follows?: { name?: string; prompt?: string } }) {
  const now = { name: name ?? '', prompt: prompt ?? '' };
  return (
    <RowGroup title={copy.rolesGroupPersona(locale)}>
      <Row title={copy.rolesPersonaName(locale)} detail={copy.rolesPersonaNameDetail(locale)} problem={problem}><SaveField label={copy.rolesPersonaName(locale)} className="w-56" maxLength={40} placeholder={follows ? follows.name ?? copy.projectsSameAsEverywhere(locale) : copy.rolesNone(locale)} value={now.name} save={(next) => save({ ...now, name: next.trim() })} /></Row>
      <Row title={copy.rolesPersonaPrompt(locale)} detail={copy.rolesPersonaPromptDetail(locale)} below={<SaveField label={copy.rolesPersonaPrompt(locale)} lines={4} maxLength={4000} placeholder={follows ? follows.prompt ?? copy.projectsSameAsEverywhere(locale) : copy.rolesNone(locale)} value={now.prompt} save={(next) => save({ ...now, prompt: next.trim() })} />} />
    </RowGroup>
  );
}
