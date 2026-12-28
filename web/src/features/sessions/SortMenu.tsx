import { ListFilterIcon } from '@/components/icons';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { DropdownMenu, DropdownMenuCheckboxItem, DropdownMenuContent, DropdownMenuGroup, DropdownMenuItem, DropdownMenuLabel, DropdownMenuRadioGroup, DropdownMenuRadioItem, DropdownMenuSeparator, DropdownMenuTrigger } from '@/components/ui/dropdown-menu';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { filterChoices, filterCount, isFiltering, noFilter, type SessionFilter } from '../../core/sessions/filter.ts';
import type { SessionSort } from '../../core/sessions/groups.ts';
import type { ListHost } from '../../core/sessions/lists.ts';
import type { SessionRow, SessionStatus } from '../../core/sessions/rows.ts';
import { sortWords, statusWords } from './session-words.ts';

const locale = navigator.language;
const SCRATCH = '';
type Props = { sort: SessionSort; setSort(sort: SessionSort): void; filter: SessionFilter; setFilter(filter: SessionFilter): void; rows: SessionRow[]; hosts: ListHost[]; /** In a page's header: a capsule with its name and how many are ticked. */ isWide?: boolean };

/** The order of the sessions, and which ones show: by what they do, their agent, their project and their host. */
export function SortMenu({ sort, setSort, filter, setFilter, rows, hosts, isWide = false }: Props) {
  const { statuses, agents, projects, scratch, hosts: hostIds } = filterChoices(rows, hosts);
  const words = { 'aria-label': copy.sessionsSortFilter(locale), title: copy.sessionsSortFilter(locale) };
  const count = filterCount(filter);
  const sorts = (['host', 'workspace', 'age', 'status'] as const).filter((one) => one !== 'host' || hosts.length > 1);
  return (
    <DropdownMenu>
      {isWide
        ? <DropdownMenuTrigger render={<Button variant={count > 0 ? 'secondary' : 'ghost'} size="sm" {...words} />}><ListFilterIcon /><span className="max-md:hidden">{copy.sessionsFilter(locale)}</span>{count > 0 && <Badge className="h-4.5 min-w-4.5 px-1 tabular-nums">{count}</Badge>}</DropdownMenuTrigger>
        : <DropdownMenuTrigger render={<Button variant={count > 0 ? 'secondary' : 'ghost'} size="icon-xs" {...words} />}><ListFilterIcon /></DropdownMenuTrigger>}
      <DropdownMenuContent className="w-56" align="end">
        <DropdownMenuGroup>
          <DropdownMenuLabel>{copy.sessionsSortBy(locale)}</DropdownMenuLabel>
          <DropdownMenuRadioGroup value={sort} onValueChange={(value) => setSort(value as SessionSort)}>
            {sorts.map((one) => <DropdownMenuRadioItem key={one} value={one}>{sortWords[one]}</DropdownMenuRadioItem>)}
          </DropdownMenuRadioGroup>
        </DropdownMenuGroup>
        <Several label={copy.sessionsFilterShow(locale)} all={statuses} words={(status) => statusWords[status as SessionStatus]} chosen={filter.statuses} choose={(chosen) => setFilter({ ...filter, statuses: chosen as SessionStatus[] })} />
        <Several label={copy.sessionsFilterAgent(locale)} all={agents} chosen={filter.agents} choose={(chosen) => setFilter({ ...filter, agents: chosen })} />
        <Several
          label={copy.sessionSortWorkspace(locale)}
          all={[{ value: SCRATCH, count: scratch }, ...projects]}
          words={(project) => project || copy.sessionScratch(locale)}
          chosen={[...(filter.scratch ? [SCRATCH] : []), ...filter.projects]}
          choose={(chosen) => setFilter({ ...filter, scratch: chosen.includes(SCRATCH), projects: chosen.filter((project) => project !== SCRATCH) })}
        />
        <Several label={copy.sessionsFilterHost(locale)} all={hostIds} words={(id) => hosts.find((host) => host.id === id)!.name} chosen={filter.hosts} choose={(chosen) => setFilter({ ...filter, hosts: chosen })} />
        {isFiltering(filter) && <><DropdownMenuSeparator /><DropdownMenuItem onClick={() => setFilter(noFilter)}>{copy.sessionsClearFilters(locale)}</DropdownMenuItem></>}
      </DropdownMenuContent>
    </DropdownMenu>
  );
}

type SeveralProps = { label: string; all: { value: string; count: number }[]; words?(one: string): string; chosen: string[]; choose(chosen: string[]): void };
function Several({ label, all, words = (one) => one, chosen, choose }: SeveralProps) {
  if (all.length === 0) return null;
  return (
    <DropdownMenuGroup>
      <DropdownMenuSeparator />
      <DropdownMenuLabel>{label}</DropdownMenuLabel>
      {all.map(({ value, count }) => (
        <DropdownMenuCheckboxItem key={value} checked={chosen.includes(value)} closeOnClick={false} onCheckedChange={(on) => choose(on ? [...chosen, value] : chosen.filter((one) => one !== value))}>
          <span className="truncate">{words(value)}</span><span className="ml-auto text-xs text-muted-foreground tabular-nums">{count}</span>
        </DropdownMenuCheckboxItem>
      ))}
    </DropdownMenuGroup>
  );
}
