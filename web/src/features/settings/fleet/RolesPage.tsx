import { useSyncExternalStore } from 'react';
import { LinkRow } from '@/components/LinkRow';
import { Row, RowGroup } from '@/components/Rows';
import { Slots } from '@/components/Slots';
import { StatusCard } from '@/components/StatusCard';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { LOCAL } from '../../../core/app/hosts.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { identityOfProfile } from '../../../core/settings/identities.ts';
import { roleRows, type FleetConfig, type RoleRow } from '../../../core/settings/roles.ts';
import type { SettingsProps } from '../settings-props.ts';
import { EpicRail } from './EpicRail.tsx';
import { FleetSettings, useProblem } from './FleetSettings.tsx';
import { isRole, problemWords, roleName, sharedWords } from './role-words.ts';
import { RoleDraft } from './RoleDraft.tsx';
import { RoleScreen } from './RoleScreen.tsx';
import { useAccounts } from './role-rows.tsx';
import { SignerAvatar } from './SignerAvatar.tsx';

const locale = navigator.language;
/** One is the reviewer itself. */
const MOST_REVIEWERS = 4;
const NEW = '+';

export const RolesPage = (props: SettingsProps) => <FleetSettings {...props}>{(config) => <Roles {...props} config={config} />}</FleetSettings>;

function Roles(props: SettingsProps & { config: FleetConfig }) {
  const { config, settings, open, hosts, inside: [key] } = props;
  const { catalog } = hosts.find(LOCAL)!;
  const { offers } = useSyncExternalStore(catalog.subscribe, catalog.state);
  const accounts = useAccounts(props).map(({ value }) => value);
  const problem = useProblem(settings);
  const rows = roleRows(config, accounts);
  const row = rows.find((one) => one.key === key);
  if (row) return <RoleScreen key={row.key} {...props} row={row} rows={rows} />;
  if (key === 'leadReviewer') {
    return <RoleDraft {...props} title={copy.rolesUseLead(locale)} detail={copy.rolesPurpose(locale, { which: 'leadReviewer' })} problem={problem('draft')} close={() => open('roles')} save={async ({ identity, provider, model, effort }) => (await settings.change('draft', 'setLeadReviewer', { draft: { identity, provider, model, ...(effort && { effort }) } })) !== undefined} />;
  }
  if (key === NEW) {
    return <RoleDraft {...props} isNamed title={copy.rolesNewParallelReviewer(locale)} detail={copy.rolesPurposeExtra(locale)} problem={problem('draft')} close={() => open('roles')} save={async (draft) => (await settings.change('draft', 'addExtraReviewer', { draft })) !== undefined} />;
  }
  const wrong = rows.filter(({ problems }) => problems.length > 0);
  const shared = sharedWords(config, rows);
  const isLeadOff = rows.every(({ key, extra }) => extra || key !== 'leadReviewer');
  const allSet = rows.length === 2 ? copy.rolesTwoSet(locale) : rows.length === 3 && !isLeadOff ? copy.rolesAllSet(locale) : copy.rolesCountSet(locale, { count: rows.length });
  const reviewers = 1 + rows.filter(({ extra }) => extra).length;
  const link = (one: RoleRow) => {
    const { profile, provider, model, effort } = one.value;
    const says = <span className="flex min-w-0 flex-col items-end"><span className="max-w-60 truncate text-foreground">{[model ?? copy.rolesNoModel(locale), effort].filter(Boolean).join(' · ')}</span><span className="max-w-60 truncate">{profile ?? copy.rolesNoIdentity(locale)}</span></span>;
    return <LinkRow key={one.key} avatar={<SignerAvatar identity={identityOfProfile(config, profile)} account={offers?.accounts.find(({ name }) => name === provider)} />} title={roleName(one, config)} detail={isRole(one.key) && !one.extra ? copy.rolesPurpose(locale, { which: one.key }) : copy.rolesPurposeExtra(locale)} value={one.problems.length > 0 ? <Badge variant="warning">{copy.rolesNeedsAttention(locale)}</Badge> : says} open={() => open(`roles/${encodeURIComponent(one.key)}`)} />;
  };
  return (
    <>
      <StatusCard tone={wrong.length > 0 ? 'attention' : 'good'} title={wrong.length > 0 ? copy.rolesNeedAttention(locale, { count: wrong.length }) : allSet}>
        {wrong.length === 0 && <p>{isLeadOff ? copy.rolesLeadOff(locale) : copy.rolesEachHas(locale)}</p>}
        {wrong.flatMap((one) => one.problems.map((what) => <p key={one.key + what}>{copy.rolesProblemLine(locale, { role: roleName(one, config), text: problemWords(what, one) })}</p>))}
        {shared && <p>{shared}</p>}
        {wrong[0] && <Button size="sm" variant="secondary" className="mt-1" onClick={() => open(`roles/${encodeURIComponent(wrong[0]!.key)}`)}>{copy.rolesOpenRole(locale, { role: roleName(wrong[0], config) })}</Button>}
      </StatusCard>
      <RowGroup title={copy.rolesRailGroup(locale)}>
        <EpicRail config={config} rows={rows} row={link} offLead={<LinkRow isOff avatar={<SignerAvatar />} title={copy.rolesRole(locale, { which: 'leadReviewer' })} detail={copy.rolesPurpose(locale, { which: 'leadReviewer' })} value={<Badge variant="secondary">{copy.rolesOff(locale)}</Badge>} open={() => open('roles/leadReviewer')} />} />
      </RowGroup>
      <RowGroup title={copy.rolesParallelGroup(locale)} note={copy.rolesRailFoot(locale)}>
        <Row title={copy.rolesParallelCount(locale, { used: reviewers, max: MOST_REVIEWERS })} detail={reviewers < MOST_REVIEWERS ? copy.rolesAddReviewerCan(locale, { count: MOST_REVIEWERS - reviewers }) : copy.rolesAddReviewerFull(locale)}>
          <Slots tone="primary" className="w-25 flex-none" busy={reviewers} total={MOST_REVIEWERS} />
          <Button size="sm" variant="secondary" disabled={reviewers >= MOST_REVIEWERS} onClick={() => open(`roles/${encodeURIComponent(NEW)}`)}>{copy.rolesParallelAdd(locale)}</Button>
        </Row>
      </RowGroup>
    </>
  );
}
