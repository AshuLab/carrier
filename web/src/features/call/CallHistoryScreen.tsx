import { PhoneIcon, SearchIcon, Trash2Icon } from '@/components/icons';
import { cn } from 'cn';
import { useState, useSyncExternalStore } from 'react';
import { useAsk } from '@/components/Ask';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { EmptyState } from '@/components/EmptyState';
import { RowButton } from '@/components/RowButton';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import { SearchField } from '@/components/SearchField';
import { toast } from '@/components/ui/toast';
import { LOCAL } from '../../core/app/hosts.ts';
import { callDays, callLength, callLog, type CallEntry } from '../../../../src/client/call/log.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { clockWords } from '../../core/preferences/time.ts';
import { dayWords } from '../day-words.ts';
import { usePreferences } from '../settings/preference-rows.tsx';
import type { SettingsProps } from '../settings/settings-props.ts';
import { useResource } from '../useResource.ts';

const locale = navigator.language;
const PAGE = 100;
const ages = [7, 30, 90];

/** Every call this machine keeps, by day, and for how long. One opens its conversation. */
export function CallHistoryScreen({ hosts, where, settings, preferences, calls }: SettingsProps) {
  const host = hosts.find(LOCAL)!;
  const listed = useSyncExternalStore(host.sessions.subscribe, host.sessions.state);
  const { phase } = useSyncExternalStore(calls.subscribe, calls.state);
  const { problems } = useSyncExternalStore(settings.changes.subscribe, settings.changes.state);
  const { value } = useResource(settings.sessions);
  const chosen = usePreferences(preferences);
  const [query, setQuery] = useState('');
  const [limit, setLimit] = useState(PAGE);
  const ask = useAsk();
  const log = callLog(listed);
  const found = callDays(log, query).flatMap(({ calls: some }) => some);
  const kept = value?.settings.callDeleteAfterDays;
  const problem = problems.callDeleteAfterDays;
  const isOn = ({ id }: CallEntry) => phase !== 'off' && phase !== 'stopped' && calls.sessionId() === id;
  const remove = async ({ id }: CallEntry) => {
    if ((await ask({ title: copy.callsDeleteTitle(locale), detail: copy.callsDeleteMessage(locale), action: copy.dictationDelete(locale), destructive: true })) === undefined) return;
    if ((await host.sessionActions.remove([id])).length > 0) return where.forget(LOCAL, id);
    toast.add({ type: 'error', title: host.sessionActions.changes.state().problems[id]?.message ?? '' });
  };
  return (
    <>
      <RowGroup>
        <Row title={copy.callsDeleteAfter(locale)} detail={copy.callsDeleteAfterDetail(locale)} problem={problem && copy.sessionsSettingsSaveFailed(locale, { error: problem.message })}>
          {kept !== undefined && (
            <ChoiceSelect<number | 'never'> label={copy.callsDeleteAfter(locale)} value={kept} choices={[...(typeof kept === 'number' && ages.includes(kept) === false ? [kept] : []), ...ages, 'never' as const].map((age) => ({ value: age, words: copy.dictationAudioLimit(locale, { days: age === 'never' ? 0 : age }) }))} choose={(age) => void settings.change('callDeleteAfterDays', 'editSessionsSettings', { changes: { callDeleteAfterDays: age } })} />
          )}
        </Row>
      </RowGroup>
      {log.length > 0 && <SearchField label={copy.callsSearch(locale)} query={query} setQuery={setQuery} />}
      {log.length === 0 && listed.loaded && <EmptyState icon={<PhoneIcon />} title={copy.callsNoneYet(locale)} line={copy.callsNoneYetLine(locale)} />}
      {log.length > 0 && found.length === 0 && <EmptyState icon={<SearchIcon />} title={copy.dictationNothingMatches(locale)} line={copy.callsNoMatchLine(locale)} />}
      {callDays(found.slice(0, limit), '').map(({ day, calls: some }) => (
        <RowGroup key={day} title={dayWords(new Date(day))}>
          {some.map((entry) => (
            <div key={entry.id} className="group/call relative flex gap-3 px-4 py-3 text-sm hover:bg-muted/50">
              <span className="w-16 shrink-0 text-xs leading-5 text-muted-foreground tabular-nums">{clockWords(entry.started, chosen, locale)}</span>
              <span className="flex min-w-0 flex-1 flex-col gap-0.5">
                <RowButton className="font-normal whitespace-normal" title={copy.callsSeeHint(locale)} onClick={() => where.open(LOCAL, { sessionId: entry.id })}><span className={cn('line-clamp-2', entry.said === undefined && 'text-muted-foreground')}>{entry.said ?? entry.answered ?? copy.callsNothingSaid(locale)}</span></RowButton>
                <span className="text-xs text-muted-foreground">{[isOn(entry) ? copy.callsNow(locale) : entry.seconds !== undefined && callLength(entry.seconds), entry.agent].filter(Boolean).join(' · ')}</span>
              </span>
              <Button variant="ghost" size="icon-sm" className="relative opacity-0 group-focus-within/call:opacity-100 group-hover/call:opacity-100 pointer-coarse:opacity-100" aria-label={copy.callsDeleteOne(locale)} title={copy.callsDeleteOne(locale)} disabled={isOn(entry)} onClick={() => void remove(entry)}><Trash2Icon /></Button>
            </div>
          ))}
        </RowGroup>
      ))}
      {found.length > limit && <Button variant="ghost" size="sm" className="self-center" onClick={() => setLimit(limit + PAGE)}>{copy.dictationShowMore(locale, { count: Math.min(PAGE, found.length - limit) })}</Button>}
    </>
  );
}
