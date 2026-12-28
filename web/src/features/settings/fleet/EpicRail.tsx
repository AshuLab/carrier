import { cn } from 'cn';
import type { ReactNode } from 'react';
import { ArrowLeftRightIcon, ArrowRightIcon } from '@/components/icons';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { FleetConfig, RoleRow } from '../../../core/settings/roles.ts';
import { roleName } from './role-words.ts';

const locale = navigator.language;

/** What passes from one role to the next, on the line that joins them: broken while the next one is off. */
const Link = ({ isBroken, children }: { isBroken?: boolean; children: ReactNode }) => (
  <div className="flex min-h-8 items-center gap-3.5 px-4 text-xs text-muted-foreground"><span aria-hidden className={cn('-my-2.5 mr-4 ml-4 self-stretch border-l-2 border-foreground/25', isBroken && 'border-dashed')} />{children}</div>
);

type Props = { config: FleetConfig; rows: RoleRow[]; /** The row of a role, which opens it. */ row(role: RoleRow): ReactNode; /** The lead reviewer while it is off. */ offLead: ReactNode };

/** The roles in the order an epic goes through them. The reviewers are one step, since they work at the same time. */
export function EpicRail({ config, rows, row, offLead }: Props) {
  const author = rows.find(({ key }) => key === 'author');
  const lead = rows.find(({ key, extra }) => key === 'leadReviewer' && !extra);
  const reviewers = rows.filter(({ key, extra }) => key === 'reviewer' || extra);
  return (
    <div className="py-1.5">
      {author && row(author)}
      <Link><span className="flex flex-wrap items-center gap-2">{copy.rolesRailOpens(locale)}<Badge variant="secondary">{copy.rolesRailAsks(locale)}</Badge></span></Link>
      <div className={cn(reviewers.length > 1 && 'relative before:absolute before:inset-x-2 before:inset-y-0 before:rounded-lg before:bg-primary/8 *:relative')}>
        {reviewers.length > 1 && <p className="px-4 pt-2.5 text-xs font-medium text-primary">{copy.rolesRailParallel(locale)}</p>}
        {reviewers.map(row)}
      </div>
      <Link isBroken={lead === undefined}>{lead ? copy.rolesRailPasses(locale, { rounds: config.limits.maxLeadRounds }) : copy.rolesRailLeadOff(locale)}</Link>
      {lead ? row(lead) : offLead}
    </div>
  );
}

/** Where a role is among the ones of an epic, and the way to the others. */
export function RoleStrip({ config, rows, current, open }: { config: FleetConfig; rows: RoleRow[]; current: string; open(key: string): void }) {
  const inOrder = [...rows.filter(({ key }) => key === 'author'), ...rows.filter(({ key, extra }) => key === 'reviewer' || extra), ...rows.filter(({ key, extra }) => key === 'leadReviewer' && !extra)];
  const isLeadOff = rows.every(({ key, extra }) => extra || key !== 'leadReviewer');
  return (
    <nav aria-label={copy.rolesInAnEpic(locale)} className="flex flex-wrap items-center gap-1.5 text-xs text-muted-foreground">
      <span>{copy.rolesInAnEpic(locale)}</span>
      {inOrder.map((role) => (
        <span key={role.key} className="flex items-center gap-1.5">
          {role.key === 'reviewer' && !role.extra && <ArrowLeftRightIcon aria-hidden className="size-3" />}
          {role.key === 'leadReviewer' && !role.extra && <ArrowRightIcon aria-hidden className="size-3" />}
          <Button size="xs" variant="secondary" className={cn(role.key === current && 'bg-primary/20 ring-[1.5px] ring-primary')} aria-current={role.key === current ? 'page' : undefined} onClick={() => open(role.key)}>{roleName(role, config)}</Button>
        </span>
      ))}
      {isLeadOff && <span className="flex items-center gap-1.5"><ArrowRightIcon aria-hidden className="size-3" /><Button size="xs" variant="secondary" onClick={() => open('leadReviewer')}>{copy.rolesRoleOff(locale, { role: copy.rolesRole(locale, { which: 'leadReviewer' }) })}</Button></span>}
    </nav>
  );
}
