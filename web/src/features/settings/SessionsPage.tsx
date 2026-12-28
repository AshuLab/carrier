import { useState, useSyncExternalStore } from 'react';
import { EmptyState } from '@/components/EmptyState';
import { Problem } from '@/components/Notice';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { NumberField } from '@/components/NumberField';
import { Row, RowGroup } from '@/components/Rows';
import { LOCAL } from '../../core/app/hosts.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { useResource } from '../useResource.ts';
import { Instructions } from './Instructions.tsx';
import { agentChoices } from './agent-choices.tsx';
import { ModelChoice } from './ModelChoice.tsx';
import { ageProblem, agesLine, usualAges } from './session-ages.ts';
import type { SettingsProps } from './settings-props.ts';
import { useAgentOptions } from '../useAgentOptions.ts';

const locale = navigator.language;
type Age = keyof typeof usualAges;

/** What a session starts with, when an idle one sleeps and when an old one goes. */
export function SessionsPage({ settings, hosts }: SettingsProps) {
  const { value, refused } = useResource(settings.sessions);
  const { problems } = useSyncExternalStore(settings.changes.subscribe, settings.changes.state);
  const [unsaved, setUnsaved] = useState<Partial<Record<Age, string>>>({});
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
  /** Deleting comes after archiving: it takes only a longer age, and none while nothing is archived. */
  const age = (key: Age, title: string, detail: string, archived?: number | 'never') => {
    const days = now[key];
    const save = (typed: string) => {
      const refusal = ageProblem(typed, archived, locale);
      setUnsaved((all) => ({ ...all, [key]: refusal }));
      if (refusal === undefined) change(key, { [key]: Number(typed) });
    };
    return (
      <Row isOff={archived === 'never'} title={title} detail={archived === 'never' ? copy.sessionAgeDeleteOff(locale) : detail} problem={unsaved[key] ?? problem(key)}>
        {typeof days === 'number' && <NumberField label={title} least={1} disabled={archived === 'never'} value={days} save={save} />}
        <ChoiceSelect label={title} disabled={archived === 'never'} value={days === 'never' ? 'never' : 'days'} choices={[{ value: 'days' as const, words: copy.sessionsSettingsDaysChoice(locale) }, { value: 'never' as const, words: copy.sessionsSettingsNever(locale) }]} choose={(next) => {
          setUnsaved((all) => ({ ...all, [key]: undefined }));
          if (next === 'never') change(key, { [key]: 'never' });
          else save(String(usualAges[key]));
        }} />
      </Row>
    );
  };
  return (
    <>
      <RowGroup title={copy.sessionsSettingsNewSessions(locale)} note={copy.sessionsSettingsNewSessionsFooter(locale)}>
        <Row title={copy.sessionsSettingsStartsWith(locale)} detail={copy.sessionsSettingsStartsWithDetail(locale)} problem={problem('starts')}>
          <ModelChoice label={copy.sessionsSettingsStartsWith(locale)} value={{ agent, model, effort }} agents={agentChoices(offers)} models={valuesOf('model')} efforts={valuesOf('effort').map(({ id }) => id)} noAgent={copy.sessionsSettingsFirstProviderShort(locale)} noModel={copy.sessionsSettingsEffortOwn(locale)} noEffort={copy.sessionsSettingsEffortOwn(locale)} choose={(next) => changeNew('starts', { agent: next.agent ?? '', model: next.model ?? '', effort: next.effort ?? '' })} />
        </Row>
        <Row title={copy.sessionsSettingsWorkIn(locale)} detail={copy.sessionsSettingsWorkInDetail(locale)} problem={problem('workIn')}>
          <ChoiceSelect label={copy.sessionsSettingsWorkIn(locale)} value={workIn} choices={[{ value: 'baseFolder' as const, words: copy.choiceWorkInBase(locale) }, { value: 'newWorktree' as const, words: copy.choiceWorkInWorktree(locale) }]} choose={(next) => changeNew('workIn', { workIn: next })} />
        </Row>
        <Row isOff={workIn !== 'newWorktree'} title={copy.sessionsSettingsStartFrom(locale)} detail={workIn === 'newWorktree' ? copy.sessionsSettingsStartFromDetail(locale) : copy.projectsStartOnlyNewWorktree(locale)} problem={problem('worktreeStart')}>
          <ChoiceSelect label={copy.sessionsSettingsStartFrom(locale)} disabled={workIn !== 'newWorktree'} value={now.worktreeStart} choices={[{ value: 'remote' as const, words: copy.projectsStartRemoteLatest(locale) }, { value: 'local' as const, words: copy.projectsStartLocalBranch(locale) }]} choose={(next) => change('worktreeStart', { worktreeStart: next })} />
        </Row>
      </RowGroup>
      <RowGroup title={copy.sessionsSettingsInstructions(locale)} note={copy.sessionsSettingsInstructionsFooter(locale)}>
        <Instructions value={now.instructions} problem={problem('instructions')} save={(instructions) => change('instructions', { instructions })} />
      </RowGroup>
      <RowGroup title={copy.sessionsSettingsIdleSessions(locale)} note={copy.sessionsSettingsIdleFooter(locale)}>
        <Row title={copy.sessionsSettingsSleepAfter(locale)} detail={copy.sessionsSettingsSleepAfterDetail(locale)} problem={problem('idleCloseMinutes')}>
          <ChoiceSelect label={copy.sessionsSettingsSleepAfter(locale)} value={now.idleCloseMinutes} choices={[{ value: 10, words: copy.choiceIdleCloseTenMinutes(locale) }, { value: 30, words: copy.choiceIdleCloseThirtyMinutes(locale) }, { value: 60, words: copy.choiceIdleCloseOneHour(locale) }]} choose={(minutes) => change('idleCloseMinutes', { idleCloseMinutes: minutes })} />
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
