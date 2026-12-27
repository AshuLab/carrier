import { useState, type ReactNode } from 'react';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { LinkRow } from '@/components/LinkRow';
import { Row, RowGroup } from '@/components/Rows';
import { SaveField } from '@/components/SaveField';
import * as copy from '../../../core/copy/copy.generated.ts';
import type { FleetConfig } from '../../../core/settings/roles.ts';
import type { SettingsProps } from '../settings-props.ts';
import { FleetFiles } from './FleetFiles.tsx';
import { FleetSettings, useProblem } from './FleetSettings.tsx';

const locale = navigator.language;
const levels = ['debug', 'info', 'warn', 'error'];

export const BehaviorPage = (props: SettingsProps) => <FleetSettings {...props}>{(config) => <><Rows {...props} config={config} /><FleetFiles ask={props.ask} /></>}</FleetSettings>;

function Rows({ settings, open, config }: SettingsProps & { config: FleetConfig }) {
  const { limits } = config;
  const problem = useProblem(settings);
  const [wrong, setWrong] = useState<Record<string, string>>({});
  type Changes = Parameters<typeof settings.change<'editBehavior'>>[2]['changes'];
  const change = (key: string, changes: Changes) => void settings.change(key, 'editBehavior', { changes });
  /** What is typed is checked here, so that a wrong one says so by its field; the host checks it again. */
  const number = (key: string, title: string, detail: string, value: number, unit: 'minutes' | 'days' | 'seconds' | 'hours' | undefined, least: number, save: (value: number) => Changes, more: { isDecimal?: boolean; disabled?: boolean; most?: number; before?: ReactNode } = {}) => (
    <Row key={key} title={title} detail={detail} problem={wrong[key] ?? problem(key)}>
      {more.before}
      <SaveField label={title} className="w-20 text-right" inputMode={more.isDecimal ? 'decimal' : 'numeric'} disabled={more.disabled} value={String(value)} save={(typed) => {
        const next = Number(typed.trim().replace(',', '.'));
        const isRight = typed.trim() !== '' && (more.isDecimal ? Number.isFinite(next) : Number.isInteger(next));
        const why = isRight === false ? copy.behaviorMustBeNumber(locale) : more.most !== undefined && (next < least || next > more.most) ? copy.engineDaysRange(locale) : more.isDecimal && next <= 0 ? copy.engineMustBeOverZero(locale) : next < least ? copy.engineMustBeAtLeast(locale, { minimum: least }) : undefined;
        setWrong(({ [key]: _, ...others }) => (why === undefined ? others : { ...others, [key]: why }));
        if (why === undefined) change(key, save(next));
      }} />
      {unit && <span className="w-8 text-xs text-muted-foreground">{copy.behaviorUnit(locale, { which: unit })}</span>}
    </Row>
  );
  const hours = limits.maxExecutionHours;
  const hasLead = config.agents.leadReviewer !== undefined;
  return (
    <>
      <RowGroup title={copy.behaviorPace(locale)}>
        {number('poll', copy.behaviorPollTitle(locale), copy.behaviorPollDetail(locale), config.pollIntervalMinutes, 'minutes', 0, (pollIntervalMinutes) => ({ pollIntervalMinutes }), { isDecimal: true })}
        {number('concurrent', copy.behaviorConcurrentTitle(locale), copy.behaviorConcurrentDetail(locale), limits.maxConcurrentEpics, undefined, 1, (maxConcurrentEpics) => ({ limits: { maxConcurrentEpics } }))}
      </RowGroup>
      <RowGroup title={copy.behaviorWrong(locale)}>
        {number('reviews', copy.behaviorReviewsTitle(locale), copy.behaviorReviewsDetail(locale), limits.maxReviews, undefined, 1, (maxReviews) => ({ limits: { maxReviews } }))}
        {number('leadRounds', copy.behaviorLeadTitle(locale), copy.behaviorLeadDetail(locale), limits.maxLeadRounds, undefined, 1, (maxLeadRounds) => ({ limits: { maxLeadRounds } }), { disabled: hasLead === false })}
        {hasLead || <LinkRow title={copy.behaviorLeadOffTitle(locale)} detail={copy.behaviorLeadOffDetail(locale)} value={copy.behaviorOpenLead(locale)} open={() => open('roles/leadReviewer')} />}
        {number('retries', copy.behaviorRetriesTitle(locale), copy.behaviorRetriesDetail(locale), limits.maxExecutionRetries, undefined, 0, (maxExecutionRetries) => ({ limits: { maxExecutionRetries } }))}
        {hours === 'unlimited'
          ? <Row title={copy.behaviorRunTimeTitle(locale)} detail={copy.behaviorRunTimeDetail(locale)} problem={problem('hours')}><TimeLimit isLimited={false} choose={() => change('hours', { limits: { maxExecutionHours: 4 } })} /></Row>
          : number('hours', copy.behaviorRunTimeTitle(locale), copy.behaviorRunTimeDetail(locale), hours, 'hours', 1, (maxExecutionHours) => ({ limits: { maxExecutionHours } }), { before: <TimeLimit isLimited choose={() => change('hours', { limits: { maxExecutionHours: 'unlimited' } })} /> })}
      </RowGroup>
      <RowGroup title={copy.behaviorHousekeeping(locale)}>
        {number('finished', copy.behaviorFinishedTitle(locale), copy.behaviorFinishedDetail(locale), config.finishedWindowDays, 'days', 1, (finishedWindowDays) => ({ finishedWindowDays }), { most: 30 })}
        {number('timeout', copy.behaviorTimeoutTitle(locale), copy.behaviorTimeoutDetail(locale), limits.githubCallTimeoutSeconds, 'seconds', 1, (githubCallTimeoutSeconds) => ({ limits: { githubCallTimeoutSeconds } }))}
        <Row title={copy.behaviorLogTitle(locale)} detail={copy.behaviorLogDetail(locale)} problem={problem('log')}><ChoiceSelect label={copy.behaviorLogTitle(locale)} value={String(config.logLevel).toLowerCase()} choices={levels.map((level) => ({ value: level, words: level }))} choose={(logLevel) => change('log', { logLevel })} /></Row>
      </RowGroup>
    </>
  );
}

const TimeLimit = ({ isLimited, choose }: { isLimited: boolean; choose(): void }) => (
  <ChoiceSelect label={copy.behaviorLimit(locale)} value={isLimited ? 'limit' : 'unlimited'} choices={[{ value: 'limit', words: copy.behaviorLimit(locale) }, { value: 'unlimited', words: copy.behaviorUnlimited(locale) }]} choose={(next) => (next === 'limit') !== isLimited && choose()} />
);
