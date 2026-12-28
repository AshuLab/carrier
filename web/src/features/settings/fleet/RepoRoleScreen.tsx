import { ChoiceSelect } from '@/components/ChoiceSelect';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { roleRows, type FleetConfig, type RoleFields, type RoleName } from '../../../core/settings/roles.ts';
import { useScreenTitle } from '../screen-title.ts';
import type { SettingsProps } from '../settings-props.ts';
import { RoleHero } from './RoleHero.tsx';
import { useResource } from '../../useResource.ts';
import { useProblem } from './FleetSettings.tsx';
import { ModelRow, PersonaRows, useAccounts, useOffers } from './role-rows.tsx';
import { isRole, roleHeadline } from './role-words.ts';

const locale = navigator.language;

/** A role in one repository: what it sets itself, over the role of everywhere. */
export function RepoRoleScreen(props: SettingsProps & { config: FleetConfig; repo: string; role: string }) {
  const { config, settings, repo, role, open } = props;
  const offers = useOffers(props);
  const login = useResource(settings.setup).value?.login;
  const accounts = useAccounts(props).map(({ value }) => value);
  const problem = useProblem(settings);
  const everywhere = roleRows(config, accounts).find(({ key, extra }) => key === role && !extra);
  const rows = roleRows(config, accounts, repo).filter(({ extra }) => !extra);
  const row = rows.find(({ key, extra }) => key === role && !extra);
  const name = isRole(role) ? copy.rolesRole(locale, { which: role }) : undefined;
  useScreenTitle(name, row && copy.watchingRoleSubtitle(locale, { repo, headline: roleHeadline(row.value) }));
  if (row === undefined || name === undefined) return null;
  const { own } = row;
  const account = offers?.accounts.find((one) => one.name === row.value.provider);
  /** The host keeps the whole of what the repository sets; with nothing left it follows Roles. */
  const save = (key: string, next: Partial<RoleFields>) => {
    const fields = Object.fromEntries(Object.entries({ ...own, ...next }).filter(([, value]) => value !== undefined)) as RoleFields;
    void settings.change(key, 'editRepoRole', { repo, role: role as RoleName, fields: Object.keys(fields).length === 0 ? null : fields });
  };
  const same = everywhere?.value.profile === undefined ? copy.projectsSameAsEverywhere(locale) : copy.watchingSameAs(locale, { profile: everywhere.value.profile });
  const isOwn = Object.keys(own).length > 0;
  return (
    <>
      <RoleHero {...{ config, row, account, login }} rows={rows} open={(other) => open(`watching/${encodeURIComponent(repo)}/${other}`)} />
      <RowGroup title={copy.rolesGroupWho(locale)} note={isOwn ? undefined : copy.watchingRoleWhoFooter(locale, { role: name })}>
        <Row title={copy.rolesIdentity(locale)} detail={copy.watchingIdentityDetail(locale)} problem={problem('identity')}>
          <ChoiceSelect label={copy.rolesIdentity(locale)} value={own.profile ?? ''} choices={[{ value: '', words: same }, ...Object.keys(config.profiles).map((profile) => ({ value: profile, words: profile }))]} choose={(profile) => save('identity', { profile: profile || undefined })} />
        </Row>
        <ModelRow {...props} title={copy.rolesModel(locale)} detail={everywhere ? `${copy.projectsSameAsEverywhere(locale)}: ${[everywhere.value.provider, everywhere.value.model, everywhere.value.effort].filter(Boolean).join(' · ')}` : copy.rolesModelDetail(locale)} value={{ agent: own.provider, model: own.model, effort: own.effort }} follows={copy.projectsSameAsEverywhere(locale)} problem={problem('model')} save={({ agent, model, effort }) => save('model', { provider: agent, model, effort })} />
      </RowGroup>
      <PersonaRows name={own.persona?.name} prompt={own.persona?.prompt} follows={everywhere?.value.persona} problem={problem('persona')} save={({ name: called, prompt }) => save('persona', { persona: called || prompt ? { ...(called && { name: called }), ...(prompt && { prompt }) } : undefined })} />
      {isOwn && <RowGroup><Row title={copy.watchingResetTitle(locale)} detail={copy.watchingResetDetail(locale, { role: name })} problem={problem('reset')}><Button size="sm" variant="secondary" onClick={() => void settings.change('reset', 'editRepoRole', { repo, role: role as RoleName, fields: null })}>{copy.watchingResetTitle(locale)}</Button></Row></RowGroup>}
    </>
  );
}
