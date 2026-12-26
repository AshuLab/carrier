import type { ListHost } from '../../core/sessions/lists.ts';
import { filterChoices, isFiltering, noFilter, type SessionFilter } from '../../core/sessions/filter.ts';
import type { SessionRow, SessionStatus } from '../../core/sessions/rows.ts';

type Props = { filter: SessionFilter; change(filter: SessionFilter): void; rows: SessionRow[]; hosts: ListHost[] };
const SCRATCH = '';

/** With no design yet: narrows the sessions by what they are doing, their agent, their project and their host. */
export function SessionsFilter({ filter, change, rows, hosts }: Props) {
  const { statuses, agents, projects, scratch, hosts: hostIds } = filterChoices(rows, hosts);
  return (
    <fieldset>
      <legend>Show only</legend>
      <Several label="Status" all={statuses} chosen={filter.statuses} choose={(chosen) => change({ ...filter, statuses: chosen as SessionStatus[] })} />
      <Several label="Agent" all={agents} chosen={filter.agents} choose={(chosen) => change({ ...filter, agents: chosen })} />
      <Several
        label="Project"
        all={[{ value: SCRATCH, count: scratch }, ...projects]}
        words={(project) => project || 'Scratch'}
        chosen={[...(filter.scratch ? [SCRATCH] : []), ...filter.projects]}
        choose={(chosen) => change({ ...filter, scratch: chosen.includes(SCRATCH), projects: chosen.filter((project) => project !== SCRATCH) })}
      />
      {hostIds.length > 0 && (
        <Several label="Host" all={hostIds} words={(id) => hosts.find((host) => host.id === id)!.name} chosen={filter.hosts} choose={(chosen) => change({ ...filter, hosts: chosen })} />
      )}
      {isFiltering(filter) && <button onClick={() => change(noFilter)}>Clear filters</button>}
    </fieldset>
  );
}

type SeveralProps = { label: string; all: { value: string; count: number }[]; words?(one: string): string; chosen: string[]; choose(chosen: string[]): void };
function Several({ label, all, words = (one) => one, chosen, choose }: SeveralProps) {
  return (
    <select multiple aria-label={label} value={chosen} onChange={({ target }) => choose([...target.selectedOptions].map(({ value }) => value))}>
      {all.map(({ value, count }) => <option key={value} value={value}>{words(value)} {count}</option>)}
    </select>
  );
}
