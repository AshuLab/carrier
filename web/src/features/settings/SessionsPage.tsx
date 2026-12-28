import { useSyncExternalStore } from 'react';
import { EmptyState } from '@/components/EmptyState';
import { Problem } from '@/components/Notice';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { Row, RowGroup } from '@/components/Rows';
import { SaveField } from '@/components/SaveField';
import { LOCAL } from '../../core/app/hosts.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { useResource } from '../useResource.ts';
import { ModelChoice } from './ModelChoice.tsx';
import { agesLine } from './session-ages.ts';
import type { SettingsProps } from './settings-props.ts';
import { useAgentOptions } from '../useAgentOptions.ts';

const locale = navigator.language;
const LONGEST = 2000;
const ages = [1, 3, 7, 14, 30, 60, 90];
type Age = 'archiveAfterDays' | 'deleteAfterDays' | 'scratchArchiveAfterDays' | 'scratchDeleteAfterDays';

/** What a session starts with, when an idle one sleeps and when an old one goes. */
export function SessionsPage({ settings, hosts }: SettingsProps) {
  const { value, refused } = useResource(settings.sessions);
  const { problems } = useSyncExternalStore(settings.changes.subscribe, settings.changes.state);
  const { catalog, connection } = hosts.find(LOCAL)!;
  const { offers } = useSyncExternalStore(catalog.subscribe, catalog.state);
  const now = value?.settings;
  const options = useAgentOptions(connection, now?.newSession.agent);
  if (now === undefined) return refused ? <Problem>{copy.sessionsSettingsUnreadable(locale, { error: refused.message })}</Problem> : <EmptyState isLoading title={copy.chatLoading(locale)} />;
  type Changes = Parameters<typeof settings.change<'editSessionsSettings'>>[2]['changes'];
  const change = (key: string, changes: Changes) => void settings.change(key, 'editSessionsSettings', { changes }).then(() => catalog.refresh());
  const problem = (key: string) => problems[key] && copy.sessionsSettingsSaveFailed(locale, { error: problems[key].message });
  const valuesOf = (id: string) => options.find((option) => option.id === id)?.values ?? [];
  const { agent, model, effort, access, workIn } = now.newSession;
  /** The whole of it is saved each time, with what is the provider's own left out. */
  const changeNew = (key: string, next: { agent?: string; model?: string; effort?: string; workIn?: string }) => {
    const kept = Object.entries({ agent, model, effort, workIn, ...next }).filter(([, one]) => one);
    change(key, { newSession: { ...Object.fromEntries(kept), ...(Object.keys(access).length > 0 && { access }) } });
  };
  /** Deleting comes after archiving, so it takes only longer ages, and none while nothing is archived. */
  const age = (key: Age, title: string, detail: string, archived?: number | 'never') => (
    <Row title={title} detail={archived === 'never' ? copy.sessionAgeDeleteOff(locale) : detail} problem={problem(key)}>
      <ChoiceSelect<number | 'never'> label={title} disabled={archived === 'never'} value={now[key]} choices={[...ages.filter((days) => days === now[key] || typeof archived !== 'number' || days > archived).map((days) => ({ value: days, words: copy.updatesDelay(locale, { days }) })), ...(typeof now[key] === 'number' && !ages.includes(now[key]) ? [{ value: now[key], words: copy.updatesDelay(locale, { days: now[key] }) }] : []), { value: 'never' as const, words: copy.sessionsSettingsNever(locale) }]} choose={(days) => change(key, { [key]: days })} />
    </Row>
  );
  return (
    <>
      <RowGroup title={copy.sessionsSettingsNewSessions(locale)} note={copy.sessionsSettingsNewSessionsFooter(locale)}>
        <Row title={copy.sessionsSettingsStartsWith(locale)} detail={copy.sessionsSettingsStartsWithDetail(locale)} problem={problem('starts')}>
          <ModelChoice label={copy.sessionsSettingsStartsWith(locale)} value={{ agent, model, effort }} agents={(offers?.agents ?? []).map(({ name, found }) => ({ value: name, words: name, disabled: !found }))} models={valuesOf('model')} efforts={valuesOf('effort').map(({ id }) => id)} noAgent={copy.sessionsSettingsFirstProvider(locale)} noModel={copy.sessionsSettingsEffortOwn(locale)} noEffort={copy.sessionsSettingsEffortOwn(locale)} choose={(next) => changeNew('starts', { agent: next.agent ?? '', model: next.model ?? '', effort: next.effort ?? '' })} />
        </Row>
        <Row title={copy.sessionsSettingsWorkIn(locale)} detail={copy.sessionsSettingsWorkInDetail(locale)} problem={problem('workIn')}>
          <ChoiceSelect label={copy.sessionsSettingsWorkIn(locale)} value={workIn} choices={[{ value: 'baseFolder' as const, words: copy.projectsWorkInBaseFolder(locale) }, { value: 'newWorktree' as const, words: copy.projectsWorkInNewWorktree(locale) }]} choose={(next) => changeNew('workIn', { workIn: next })} />
        </Row>
        <Row title={copy.sessionsSettingsStartFrom(locale)} detail={workIn === 'newWorktree' ? copy.sessionsSettingsStartFromDetail(locale) : copy.projectsStartOnlyNewWorktree(locale)} problem={problem('worktreeStart')}>
          <ChoiceSelect label={copy.sessionsSettingsStartFrom(locale)} disabled={workIn !== 'newWorktree'} value={now.worktreeStart} choices={[{ value: 'remote' as const, words: copy.projectsStartRemoteLatest(locale) }, { value: 'local' as const, words: copy.projectsStartLocalBranch(locale) }]} choose={(next) => change('worktreeStart', { worktreeStart: next })} />
        </Row>
      </RowGroup>
      <RowGroup title={copy.sessionsSettingsInstructions(locale)} note={copy.sessionsSettingsInstructionsFooter(locale)}>
        <Row title={copy.sessionsSettingsInstructions(locale)} detail={copy.sessionsSettingsInstructionsDetail(locale)} problem={problem('instructions')} below={<SaveField label={copy.sessionsSettingsInstructions(locale)} lines={5} maxLength={LONGEST} placeholder={copy.sessionsSettingsInstructionsPlaceholder(locale)} value={now.instructions} save={(instructions) => change('instructions', { instructions })} />}>
          <span className="text-xs text-muted-foreground tabular-nums">{copy.sessionsSettingsInstructionsCount(locale, { used: now.instructions.length, max: LONGEST })}</span>
        </Row>
      </RowGroup>
      <RowGroup title={copy.sessionsSettingsIdleSessions(locale)} note={copy.sessionsSettingsIdleFooter(locale)}>
        <Row title={copy.sessionsSettingsSleepAfter(locale)} detail={copy.sessionsSettingsSleepAfterDetail(locale)} problem={problem('idleCloseMinutes')}>
          <ChoiceSelect label={copy.sessionsSettingsSleepAfter(locale)} value={now.idleCloseMinutes} choices={[10, 30, 60].map((minutes) => ({ value: minutes, words: `${minutes} ${copy.behaviorUnit(locale, { which: 'minutes' })}` }))} choose={(minutes) => change('idleCloseMinutes', { idleCloseMinutes: minutes })} />
        </Row>
      </RowGroup>
      <RowGroup title={copy.sessionsSettingsArchiveAndDelete(locale)} note={[agesLine(now.archiveAfterDays, now.deleteAfterDays, new Date(), locale), ...(now.archiveAfterDays === 'never' ? [] : [copy.sessionsSettingsArchiveFooter(locale)])].join(' ')}>
        {age('archiveAfterDays', copy.sessionsSettingsArchiveAfter(locale), copy.sessionsSettingsArchiveAfterDetail(locale))}
        {age('deleteAfterDays', copy.sessionsSettingsDeleteAfter(locale), copy.sessionsSettingsDeleteAfterDetail(locale), now.archiveAfterDays)}
      </RowGroup>
      <RowGroup title={copy.sessionsSettingsScratch(locale)} note={`${agesLine(now.scratchArchiveAfterDays, now.scratchDeleteAfterDays, new Date(), locale)} ${copy.sessionsSettingsScratchFooter(locale)}`}>
        {age('scratchArchiveAfterDays', copy.sessionsSettingsArchiveAfter(locale), copy.sessionsSettingsScratchArchiveAfterDetail(locale))}
        {age('scratchDeleteAfterDays', copy.sessionsSettingsDeleteAfter(locale), copy.sessionsSettingsScratchDeleteAfterDetail(locale), now.scratchArchiveAfterDays)}
      </RowGroup>
    </>
  );
}
