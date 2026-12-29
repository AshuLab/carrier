import { Problem } from '@/components/Notice';
import { useAsk } from '@/components/Ask';
import { Row, RowGroup } from '@/components/Rows';
import { SaveField } from '@/components/SaveField';
import { Switch } from '@/components/ui/switch';
import { useState } from 'react';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { identityOfProfile } from '../../../core/settings/identities.ts';
import { rolesSharing, type FleetConfig, type RoleFields, type RoleName, type RoleRow } from '../../../core/settings/roles.ts';
import { useResource } from '../../useResource.ts';
import type { Chosen } from '../ModelChoice.tsx';
import { useScreenTitle } from '../screen-title.ts';
import type { SettingsProps } from '../settings-props.ts';
import { useProblem } from './FleetSettings.tsx';
import { IdentityRow, ModelRow, PersonaRows, useOffers } from './role-rows.tsx';
import { problemWords, roleHeadline, roleName, sharedWords } from './role-words.ts';
import { RoleHero } from './RoleHero.tsx';
import { SkillRows } from './SkillRows.tsx';

const locale = navigator.language;
type Step = { provider: string; model?: string; effort?: string };

/** A role of every repository: who it is, what it runs with, where it goes when its tokens run out and the skill of each stage. */
export function RoleScreen(props: SettingsProps & { config: FleetConfig; row: RoleRow; rows: RoleRow[] }) {
  const { config, row, rows, settings, open } = props;
  const { key, extra, value } = row;
  const ask = useAsk();
  const problem = useProblem(settings);
  const role = extra ? { extraReviewer: key } : (key as RoleName);
  const name = roleName(row, config);
  useScreenTitle(name, roleHeadline(value));
  const account = useOffers(props)?.accounts.find((one) => one.name === value.provider);
  const login = useResource(settings.setup).value?.login;
  const [isAdding, setAdding] = useState(false);
  const isLead = key === 'leadReviewer' && extra === false;
  const own = extra ? config.agents.extraReviewers?.[key] : undefined;
  const steps = (extra ? own?.failover : config.failover?.roles?.[key as RoleName]) as Step[] | undefined;
  const sharing = rolesSharing(config, rows, row);
  const persona = value.persona as RoleFields['persona'];
  const edit = (field: string, changes: Parameters<typeof settings.change<'editRole'>>[2]['changes']) => void settings.change(field, 'editRole', { role, changes });
  const saveStep = (at: 0 | 1, { agent, model, effort }: Chosen) => {
    const next = agent === undefined ? null : { provider: agent, ...(model && { model }), ...(effort && { effort }) };
    const [first = null, second = null] = steps ?? [];
    // with no first step the second takes its place
    const [one, two] = at === 0 ? [next, second] : [first, next];
    void settings.change('failover', 'editFailover', { role, first: one ?? two, second: one === null ? null : two });
  };
  const step = (at: 0 | 1) => (
    <ModelRow {...props} key={at} title={at === 0 ? copy.rolesTryFirst(locale) : copy.rolesThenTry(locale)} detail={at === 0 ? copy.rolesTryFirstDetail(locale) : copy.rolesOptional(locale)} value={{ agent: steps?.[at]?.provider, model: steps?.[at]?.model, effort: steps?.[at]?.effort }} follows={copy.rolesNone(locale)} noModel={copy.sessionsSettingsEffortOwn(locale)} noEffort={copy.rolesAsTheRole(locale)} problem={at === 0 ? problem('failover') : undefined} save={(next) => saveStep(at, next)} />
  );
  const remove = async () => {
    const said = await ask({ title: copy.rolesRemoveAlert(locale, { name }), detail: copy.rolesRemoveMessage(locale), action: copy.rolesRemoveConfirm(locale), destructive: true });
    if (said === undefined) return;
    const done = isLead ? await settings.change('remove', 'setLeadReviewer', { draft: null }) : await settings.change('remove', 'removeExtraReviewer', { key });
    if (done !== undefined) open('roles');
  };
  return (
    <>
      <RoleHero {...{ config, rows, row, account, login }} type={own?.type} open={(other) => open(`roles/${encodeURIComponent(other)}`)} />
      {row.problems.length > 0 && <Problem>{row.problems.map((what) => <p key={what}>{copy.rolesProblemLine(locale, { role: name, text: problemWords(what, row) })}</p>)}</Problem>}
      <RowGroup title={copy.rolesGroupWho(locale)} note={isLead ? sharing.some((one) => one.key === 'author') && copy.rolesLeadSignsAsAuthor(locale) : !extra && sharedWords(config, rows)}>
        {own && <Row title={copy.rolesExtraNameTitle(locale)} detail={copy.rolesExtraNameDetail(locale)} problem={problem('name')}><SaveField label={copy.rolesExtraNameTitle(locale)} className="w-56" maxLength={40} value={own.name} save={(next) => edit('name', { name: next })} /></Row>}
        {own && <Row title={copy.rolesExtraTypeTitle(locale)} detail={copy.rolesExtraTypeDetail(locale)} problem={problem('type')}><SaveField label={copy.rolesExtraTypeTitle(locale)} className="w-56" maxLength={40} value={own.type} save={(next) => edit('type', { type: next })} /></Row>}
        <IdentityRow settings={settings} identity={identityOfProfile(config, value.profile)} problem={problem('identity')} choose={(identity) => edit('identity', { identity })} open={open} />
        {sharing.length > 0 && <Row title={copy.rolesSharedWithTitle(locale)} detail={copy.rolesSharedWithDetail(locale)}>{sharing.map((other) => <Button key={other.key} size="sm" variant="secondary" onClick={() => open(`roles/${encodeURIComponent(other.key)}`)}>{roleName(other, config)}</Button>)}</Row>}
        <ModelRow {...props} title={copy.rolesModel(locale)} detail={copy.rolesModelDetail(locale)} value={{ agent: value.provider, model: value.model, effort: value.effort }} problem={problem('model')} save={({ agent, model, effort }) => edit('model', { provider: agent, model, effort: effort ?? null })} />
      </RowGroup>
      <PersonaRows name={persona?.name} prompt={persona?.prompt} problem={problem('persona')} save={({ name: called, prompt }) => void settings.change('persona', 'editPersona', { role, name: called || null, prompt: prompt || null })} />
      <SkillRows {...props} role={role} />
      <RowGroup title={copy.rolesGroupTokens(locale)} note={steps && steps.length > 2 ? copy.rolesMoreSteps(locale, { count: steps.length - 2 }) : (isLead || extra) && !steps?.length ? copy.rolesSameAsReviewer(locale) : undefined}>
        <Row htmlFor="role-switches" title={copy.rolesSwitch(locale)} detail={copy.rolesSwitchDetail(locale)}><Switch id="role-switches" checked={isAdding || (steps?.length ?? 0) > 0} onCheckedChange={(on) => {
          setAdding(on);
          if (on === false && steps?.length) void settings.change('failover', 'editFailover', { role, first: null, second: null });
        }} /></Row>
        {(isAdding || (steps?.length ?? 0) > 0) && step(0)}
        {steps?.[0] && step(1)}
      </RowGroup>
      {(own || isLead) && <RowGroup><Row title={copy.rolesRemoveTitle(locale, { name })} detail={copy.rolesRemoveDetail(locale)} problem={problem('remove')}><Button size="sm" variant="destructive" onClick={() => void remove()}>{copy.rolesRemoveButton(locale)}</Button></Row></RowGroup>}
    </>
  );
}
