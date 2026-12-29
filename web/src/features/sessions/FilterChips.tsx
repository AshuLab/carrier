import { XIcon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { isFiltering, noFilter, type SessionFilter } from '../../core/sessions/filter.ts';
import type { ListHost } from '../../core/sessions/lists.ts';
import { statusWords } from './session-words.ts';

const locale = navigator.language;

/** What the list is narrowed by, each with the way to take it off. */
export function FilterChips({ filter, setFilter, hosts }: { filter: SessionFilter; setFilter(filter: SessionFilter): void; hosts: ListHost[] }) {
  if (isFiltering(filter) === false) return null;
  const { statuses, agents, projects, scratch, hosts: hostIds } = filter;
  const without = <Value,>(all: Value[], one: Value) => all.filter((other) => other !== one);
  const chips = [
    ...statuses.map((one) => ({ words: statusWords[one], left: { statuses: without(statuses, one) } })),
    ...agents.map((one) => ({ words: one, left: { agents: without(agents, one) } })),
    ...(scratch ? [{ words: copy.sessionScratch(locale), left: { scratch: false } }] : []),
    ...projects.map((one) => ({ words: one, left: { projects: without(projects, one) } })),
    ...hostIds.map((one) => ({ words: hosts.find(({ id }) => id === one)?.name ?? one, left: { hosts: without(hostIds, one) } })),
  ];
  return (
    <div className="flex flex-wrap gap-1">
      {chips.map(({ words, left }, at) => <Button key={`${at} ${words}`} variant="secondary" size="xs" className="max-w-full" aria-label={copy.sessionsRemoveFilter(locale, { name: words })} onClick={() => setFilter({ ...filter, ...left })}><span className="truncate">{words}</span><XIcon /></Button>)}
      <Button variant="ghost" size="xs" onClick={() => setFilter(noFilter)}>{copy.sessionsClearFilters(locale)}</Button>
    </div>
  );
}
