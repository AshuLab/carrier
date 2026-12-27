import { BotIcon, PlusIcon } from '@/components/icons';
import { Notice, Problem } from '@/components/Notice';
import { LinkRow } from '@/components/LinkRow';
import { Row, RowGroup } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import * as copy from '../../../core/copy/copy.generated.ts';
import { roleRows, sharedIdentity, type FleetConfig, type RoleRow } from '../../../core/settings/roles.ts';
import type { SettingsProps } from '../settings-props.ts';
import { EpicRail } from './EpicRail.tsx';
import { FleetSettings, useProblem } from './FleetSettings.tsx';
import { isRole, problemWords, roleHeadline, roleName } from './role-words.ts';
import { RoleDraft } from './RoleDraft.tsx';
import { RoleScreen } from './RoleScreen.tsx';
import { useAccounts } from './role-rows.tsx';

const locale = navigator.language;
/** One is the reviewer itself. */
const MOST_REVIEWERS = 4;
const NEW = '+';

export const RolesPage = (props: SettingsProps) => <FleetSettings {...props}>{(config) => <Roles {...props} config={config} />}</FleetSettings>;

function Roles(props: SettingsProps & { config: FleetConfig }) {
  const { config, settings, open, inside: [key] } = props;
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
  const shared = sharedIdentity(rows);
  const reviewers = 1 + rows.filter(({ extra }) => extra).length;
  const link = (one: RoleRow) => (
    <LinkRow key={one.key} icon={<BotIcon />} title={roleName(one, config)} detail={<>{isRole(one.key) && !one.extra ? copy.rolesPurpose(locale, { which: one.key }) : copy.rolesExtraType(locale, { type: config.agents.extraReviewers?.[one.key]?.type ?? '' })}<br />{roleHeadline(one.value)}</>} value={one.problems.length > 0 ? <Badge variant="destructive">{copy.rolesNeedsAttention(locale)}</Badge> : one.value.profile} open={() => open(`roles/${encodeURIComponent(one.key)}`)} />
  );
  return (
    <>
      {wrong.length > 0 ? (
        <Problem title={copy.rolesNeedAttention(locale, { count: wrong.length })}>{wrong.flatMap((one) => one.problems.map((what) => <p key={one.key + what}>{copy.rolesProblemLine(locale, { role: roleName(one, config), text: problemWords(what, one) })}</p>))}</Problem>
      ) : <p role="status" className="px-1 text-sm text-muted-foreground">{copy.rolesCountSet(locale, { count: rows.length })} · {copy.rolesEachHas(locale)}</p>}
      {shared && <Notice>{copy.rolesSharedSame(locale, { profile: shared })}</Notice>}
      <RowGroup title={copy.rolesRailGroup(locale)} note={copy.rolesRailFoot(locale)} className="divide-y-0">
        <EpicRail config={config} rows={rows} row={link} offLead={<LinkRow icon={<BotIcon />} title={copy.rolesRole(locale, { which: 'leadReviewer' })} detail={copy.rolesPurpose(locale, { which: 'leadReviewer' })} value={copy.rolesOff(locale)} open={() => open('roles/leadReviewer')} />} />
      </RowGroup>
      <RowGroup title={copy.rolesParallelGroup(locale)}>
        <Row title={copy.rolesParallelCount(locale, { used: reviewers, max: MOST_REVIEWERS })} detail={reviewers < MOST_REVIEWERS ? copy.rolesAddReviewerCan(locale, { count: MOST_REVIEWERS - reviewers }) : copy.rolesAddReviewerFull(locale)}>
          <Button size="sm" variant="outline" disabled={reviewers >= MOST_REVIEWERS} onClick={() => open(`roles/${encodeURIComponent(NEW)}`)}><PlusIcon />{copy.rolesParallelAdd(locale)}</Button>
        </Row>
      </RowGroup>
    </>
  );
}
