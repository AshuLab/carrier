import { ChoiceSelect } from '@/components/ChoiceSelect';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import * as copy from '../../../core/copy/copy.generated.ts';
import { roleRows, type FleetConfig, type RoleFields, type RoleName } from '../../../core/settings/roles.ts';
import type { SettingsProps } from '../settings-props.ts';
import { useProblem } from './FleetSettings.tsx';
import { ModelRow, PersonaRows, useAccounts } from './role-rows.tsx';
import { isRole, roleHeadline } from './role-words.ts';

const locale = navigator.language;

/** A role in one repository: what it sets itself, over the role of everywhere. */
export function RepoRoleScreen(props: SettingsProps & { config: FleetConfig; repo: string; role: string }) {
  const { config, settings, repo, role } = props;
  const accounts = useAccounts(props).map(({ value }) => value);
  const problem = useProblem(settings);
  const everywhere = roleRows(config, accounts).find(({ key, extra }) => key === role && !extra);
  const row = roleRows(config, accounts, repo).find(({ key, extra }) => key === role && !extra);
  if (row === undefined || isRole(role) === false) return null;
  const { own } = row;
  const name = copy.rolesRole(locale, { which: role as RoleName });
  /** The host keeps the whole of what the repository sets; with nothing left it follows Roles. */
  const save = (key: string, next: Partial<RoleFields>) => {
    const fields = Object.fromEntries(Object.entries({ ...own, ...next }).filter(([, value]) => value !== undefined)) as RoleFields;
    void settings.change(key, 'editRepoRole', { repo, role: role as RoleName, fields: Object.keys(fields).length === 0 ? null : fields });
  };
  const same = everywhere?.value.profile === undefined ? copy.projectsSameAsEverywhere(locale) : copy.watchingSameAs(locale, { profile: everywhere.value.profile });
  const isOwn = Object.keys(own).length > 0;
  return (
    <>
      <h2 className="px-1 text-base font-medium">{copy.watchingRoleSubtitle(locale, { repo, headline: name })}</h2>
      <RowGroup title={copy.rolesGroupWho(locale)} note={isOwn ? undefined : copy.watchingRoleWhoFooter(locale, { role: name })}>
        <Row title={copy.rolesIdentity(locale)} detail={copy.watchingIdentityDetail(locale)} problem={problem('identity')}>
          <ChoiceSelect label={copy.rolesIdentity(locale)} value={own.profile ?? ''} choices={[{ value: '', words: same }, ...Object.keys(config.profiles).map((profile) => ({ value: profile, words: profile }))]} choose={(profile) => save('identity', { profile: profile || undefined })} />
        </Row>
        <ModelRow {...props} title={copy.rolesModel(locale)} detail={everywhere ? `${copy.projectsSameAsEverywhere(locale)}: ${roleHeadline(everywhere.value)}` : copy.rolesModelDetail(locale)} value={{ agent: own.provider, model: own.model, effort: own.effort }} follows={copy.projectsSameAsEverywhere(locale)} problem={problem('model')} save={({ agent, model, effort }) => save('model', { provider: agent, model, effort })} />
      </RowGroup>
      <PersonaRows name={own.persona?.name} prompt={own.persona?.prompt} follows={everywhere?.value.persona} problem={problem('persona')} save={({ name: called, prompt }) => save('persona', { persona: called || prompt ? { ...(called && { name: called }), ...(prompt && { prompt }) } : undefined })} />
      {isOwn && <RowGroup><Row title={copy.watchingResetTitle(locale)} detail={copy.watchingResetDetail(locale, { role: name })} problem={problem('reset')}><Button size="sm" variant="outline" onClick={() => void settings.change('reset', 'editRepoRole', { repo, role: role as RoleName, fields: null })}>{copy.watchingResetTitle(locale)}</Button></Row></RowGroup>}
    </>
  );
}
