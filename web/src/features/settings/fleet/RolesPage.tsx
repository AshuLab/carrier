import { AlertTriangleIcon, BotIcon, PlusIcon } from 'lucide-react';
import { LinkRow } from '@/components/LinkRow';
import { RowGroup } from '@/components/Rows';
import { Alert, AlertDescription, AlertTitle } from '@/components/ui/alert';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import * as copy from '../../../core/copy/copy.generated.ts';
import { roleRows, sharedIdentity, type FleetConfig, type RoleRow } from '../../../core/settings/roles.ts';
import type { SettingsProps } from '../settings-props.ts';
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
  if (row) return <RoleScreen key={row.key} {...props} row={row} />;
  if (key === 'leadReviewer') {
    return <RoleDraft {...props} title={copy.rolesUseLead(locale)} detail={copy.rolesPurpose(locale, { which: 'leadReviewer' })} problem={problem('draft')} close={() => open('roles')} save={async ({ identity, provider, model, effort }) => (await settings.change('draft', 'setLeadReviewer', { draft: { identity, provider, model, ...(effort && { effort }) } })) !== undefined} />;
  }
  if (key === NEW) {
    return <RoleDraft {...props} isNamed title={copy.rolesNewParallelReviewer(locale)} detail={copy.rolesPurposeExtra(locale)} problem={problem('draft')} close={() => open('roles')} save={async (draft) => (await settings.change('draft', 'addExtraReviewer', { draft })) !== undefined} />;
  }
  const wrong = rows.filter(({ problems }) => problems.length > 0);
  const shared = sharedIdentity(rows);
  const hasLead = rows.some((one) => one.key === 'leadReviewer');
  const extras = rows.filter(({ extra }) => extra);
  const link = (one: RoleRow) => (
    <LinkRow key={one.key} icon={<BotIcon />} title={roleName(one, config)} detail={<>{isRole(one.key) && !one.extra ? copy.rolesPurpose(locale, { which: one.key }) : copy.rolesExtraType(locale, { type: config.agents.extraReviewers?.[one.key]?.type ?? '' })}<br />{roleHeadline(one.value)}</>} value={one.problems.length > 0 ? <Badge variant="destructive">{copy.rolesNeedsAttention(locale)}</Badge> : one.value.profile} open={() => open(`roles/${encodeURIComponent(one.key)}`)} />
  );
  return (
    <>
      {wrong.length > 0 ? (
        <Alert variant="destructive"><AlertTriangleIcon /><AlertTitle>{copy.rolesNeedAttention(locale, { count: wrong.length })}</AlertTitle><AlertDescription>{wrong.flatMap((one) => one.problems.map((what) => <p key={one.key + what}>{copy.rolesProblemLine(locale, { role: roleName(one, config), text: problemWords(what, one) })}</p>))}</AlertDescription></Alert>
      ) : <p role="status" className="px-1 text-sm text-muted-foreground">{copy.rolesCountSet(locale, { count: rows.length })} · {copy.rolesEachHas(locale)}</p>}
      {shared && <Alert><AlertDescription>{copy.rolesSharedSame(locale, { profile: shared })}</AlertDescription></Alert>}
      <RowGroup title={copy.rolesRailGroup(locale)}>
        {rows.filter(({ extra }) => !extra).map(link)}
        {hasLead || <LinkRow icon={<BotIcon />} title={copy.rolesRole(locale, { which: 'leadReviewer' })} detail={copy.rolesPurpose(locale, { which: 'leadReviewer' })} value={copy.rolesOff(locale)} open={() => open('roles/leadReviewer')} />}
      </RowGroup>
      <RowGroup title={copy.rolesParallelGroup(locale)} note={copy.rolesRailFoot(locale)} action={<Button size="sm" variant="outline" disabled={extras.length + 1 >= MOST_REVIEWERS} title={extras.length + 1 >= MOST_REVIEWERS ? copy.rolesAddReviewerFull(locale) : undefined} onClick={() => open(`roles/${encodeURIComponent(NEW)}`)}><PlusIcon />{copy.rolesParallelAdd(locale)}</Button>}>
        {extras.map(link)}
        {extras.length === 0 && <p className="px-4 py-3 text-sm text-muted-foreground">{copy.rolesAddReviewerCan(locale, { count: MOST_REVIEWERS - 1 })}</p>}
      </RowGroup>
    </>
  );
}
