import type { ListHost } from '../../core/sessions/lists.ts';
import type { SessionFilter } from '../../core/sessions/filter.ts';
import { sessionStatuses, type SessionRow, type SessionStatus } from '../../core/sessions/rows.ts';

type Props = { filter: SessionFilter; change(filter: SessionFilter): void; rows: SessionRow[]; hosts: ListHost[] };
const SCRATCH = '';

/** With no design yet: narrows the sessions by what they are doing, their agent, their project and their host. */
export function SessionsFilter({ filter, change, rows, hosts }: Props) {
  const agents = [...new Set(rows.map(({ session }) => session.agent))].sort();
  const projects = [...new Set(rows.filter(({ session }) => session.scratch === false).map(({ project }) => project))].sort();
  return (
    <fieldset>
      <legend>Show only</legend>
      <Several label="Status" all={sessionStatuses} chosen={filter.statuses} choose={(statuses) => change({ ...filter, statuses: statuses as SessionStatus[] })} />
      <Several label="Agent" all={agents} chosen={filter.agents} choose={(chosen) => change({ ...filter, agents: chosen })} />
      <Several
        label="Project"
        all={[SCRATCH, ...projects]}
        words={(project) => project || 'Scratch'}
        chosen={[...(filter.scratch ? [SCRATCH] : []), ...filter.projects]}
        choose={(chosen) => change({ ...filter, scratch: chosen.includes(SCRATCH), projects: chosen.filter((project) => project !== SCRATCH) })}
      />
      {hosts.length > 1 && (
        <Several
          label="Host"
          all={hosts.map(({ id }) => id)}
          words={(id) => hosts.find((host) => host.id === id)!.name}
          chosen={filter.hosts}
          choose={(chosen) => change({ ...filter, hosts: chosen })}
        />
      )}
    </fieldset>
  );
}

type SeveralProps = { label: string; all: readonly string[]; words?(one: string): string; chosen: string[]; choose(chosen: string[]): void };
function Several({ label, all, words = (one) => one, chosen, choose }: SeveralProps) {
  return (
    <select multiple aria-label={label} value={chosen} onChange={({ target }) => choose([...target.selectedOptions].map(({ value }) => value))}>
      {all.map((one) => <option key={one} value={one}>{words(one)}</option>)}
    </select>
  );
}
