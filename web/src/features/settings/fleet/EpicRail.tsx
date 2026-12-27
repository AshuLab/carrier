import { cn } from 'cn';
import type { ReactNode } from 'react';
import { ArrowRightIcon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import * as copy from '../../../core/copy/copy.generated.ts';
import type { FleetConfig, RoleRow } from '../../../core/settings/roles.ts';
import { roleName } from './role-words.ts';

const locale = navigator.language;

/** What passes from one role to the next, on the line that joins them: broken while the next one is off. */
const Link = ({ isBroken, children }: { isBroken?: boolean; children: ReactNode }) => (
  <div className="flex min-h-9 items-center gap-3 pl-4 text-xs text-muted-foreground"><span aria-hidden className={cn('mx-3.5 self-stretch border-l-2', isBroken && 'border-dashed')} />{children}</div>
);

type Props = { config: FleetConfig; rows: RoleRow[]; /** The row of a role, which opens it. */ row(role: RoleRow): ReactNode; /** The lead reviewer while it is off. */ offLead: ReactNode };

/** The roles in the order an epic goes through them. The reviewers are one step, since they work at the same time. */
export function EpicRail({ config, rows, row, offLead }: Props) {
  const author = rows.find(({ key }) => key === 'author');
  const lead = rows.find(({ key, extra }) => key === 'leadReviewer' && !extra);
  const reviewers = rows.filter(({ key, extra }) => key === 'reviewer' || extra);
  return (
    <>
      {author && row(author)}
      <Link>{copy.rolesRailOpens(locale)} · {copy.rolesRailAsks(locale)}</Link>
      <div className={cn(reviewers.length > 1 && 'bg-muted/40')}>
        {reviewers.length > 1 && <p className="px-4 pt-2.5 text-xs font-medium">{copy.rolesRailParallel(locale)}</p>}
        {reviewers.map(row)}
      </div>
      <Link isBroken={lead === undefined}>{lead ? copy.rolesRailPasses(locale, { rounds: config.limits.maxLeadRounds }) : copy.rolesRailLeadOff(locale)}</Link>
      {lead ? row(lead) : offLead}
    </>
  );
}

/** Where a role is among the ones of an epic, and the way to the others. */
export function RoleStrip({ config, rows, current, open }: { config: FleetConfig; rows: RoleRow[]; current: string; open(key: string): void }) {
  const inOrder = [...rows.filter(({ key }) => key === 'author'), ...rows.filter(({ key, extra }) => key === 'reviewer' || extra), ...rows.filter(({ key, extra }) => key === 'leadReviewer' && !extra)];
  return (
    <nav aria-label={copy.rolesInAnEpic(locale)} className="flex flex-wrap items-center gap-1.5 px-1 text-xs text-muted-foreground">
      <span>{copy.rolesInAnEpic(locale)}</span>
      {inOrder.map((role) => (
        <span key={role.key} className="flex items-center gap-1.5">
          {(role.key === 'reviewer' || role.key === 'leadReviewer') && !role.extra && <ArrowRightIcon aria-hidden className="size-3" />}
          <Button size="xs" variant={role.key === current ? 'secondary' : 'outline'} aria-current={role.key === current ? 'page' : undefined} onClick={() => open(role.key)}>{roleName(role, config)}</Button>
        </span>
      ))}
    </nav>
  );
}
