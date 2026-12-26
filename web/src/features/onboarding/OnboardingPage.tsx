import { useSyncExternalStore } from 'react';
import * as copy from '../../core/copy/copy.generated.ts';
import { toolRows, type Checks } from '../../core/machine/checks.ts';
import { onboardingSteps, type Onboarding, type PermissionRow } from '../../core/onboarding/onboarding.ts';
import { preferenceShapes } from '../../core/preferences/preferences.generated.ts';
import type { PreferencesStore } from '../../core/preferences/preferences.ts';
import { doneWords, permissionName, toolDetail, toolState } from './words.ts';

type Props = { flow: Onboarding; checks: Checks; preferences: PreferencesStore; locale: string };

/** The first run, with no design yet: it takes the whole page, so nothing behind it acts. */
export function OnboardingPage({ flow, checks, preferences, locale }: Props) {
  const { step } = useSyncExternalStore(flow.subscribe, flow.state);
  const at = onboardingSteps.indexOf(step);
  const steps = { welcome: Welcome, look: Look, tools: Tools, permissions: SystemPermissions, done: Done };
  const Step = steps[step];
  return (
    <main>
      <p role="status">{copy.onboardingStepPosition(locale, { step: at + 1, total: onboardingSteps.length })}</p>
      <form
        key={step}
        onSubmit={(event) => {
          event.preventDefault();
          if (step === 'done') flow.finish();
          else flow.next();
        }}
      >
        <Step {...{ flow, checks, preferences, locale }} />
        {at > 0 && step !== 'done' && <button type="button" onClick={flow.back}>{copy.onboardingBack(locale)}</button>}{' '}
        <button autoFocus>{step === 'done' ? copy.onboardingStart(locale) : copy.onboardingContinue(locale)}</button>{' '}
        {step === 'welcome' && <button type="button" onClick={flow.finish}>{copy.onboardingSkip(locale)}</button>}
      </form>
    </main>
  );
}

const Welcome = ({ locale }: Props) => <><h1>{copy.onboardingWelcomeTitle(locale)}</h1><p>{copy.onboardingWelcomeLead(locale)}</p></>;

/** The colours come with the design, and the accent with them. */
function Look({ preferences, locale }: Props) {
  const chosen = useSyncExternalStore(preferences.subscribe, preferences.state);
  const choice = (name: 'appearance.colorScheme' | 'appearance.theme') => (
    <select aria-label={name} value={chosen[name]} onChange={({ target }) => preferences.set(name, target.value as never)}>
      {preferenceShapes[name].map((value) => <option key={value}>{value}</option>)}
    </select>
  );
  return <><h1>{copy.onboardingLookTitle(locale)}</h1><p>{copy.onboardingLookLead(locale)}</p>{choice('appearance.colorScheme')} {choice('appearance.theme')}</>;
}

function Tools({ checks, locale }: Props) {
  const rows = toolRows(useSyncExternalStore(checks.subscribe, checks.state));
  return (
    <>
      <h1>{copy.onboardingToolsTitle(locale)}</h1>
      <p>{copy.onboardingToolsLead(locale)}</p>
      <ul>
        {rows.map((row) => (
          <li key={row.tool}>
            {copy.onboardingToolName(locale, { which: row.tool })} {toolState(row, locale)} {toolDetail(row, locale)}
            {row.command && <> <code>{row.command}</code> <button type="button" onClick={() => void navigator.clipboard.writeText(row.command!)}>{copy.onboardingCopy(locale)}</button></>}
          </li>
        ))}
      </ul>
      <button type="button" onClick={() => void checks.look()}>{copy.aboutCheckNow(locale)}</button>
    </>
  );
}

function SystemPermissions({ flow, locale }: Props) {
  const { permissions = [] } = useSyncExternalStore(flow.subscribe, flow.state);
  const row = ({ name, offer }: PermissionRow) => (
    <li key={name}>
      {permissionName(name, locale)}: {copy.onboardingPermissionDetail(locale, { which: name })}{' '}
      {offer === 'allowed' && copy.dictationStateAllowed(locale)}
      {offer === 'ask' && <button type="button" onClick={() => void flow.ask(name)}>{copy.notificationsAllow(locale)}</button>}
      {offer === 'openSettings' && <button type="button" onClick={() => flow.openSettings(name)}>{copy.notificationsOpenSystemSettings(locale)}</button>}
    </li>
  );
  const ofAgents = permissions.filter(({ name }) => name !== 'notifications');
  return (
    <>
      <h1>{copy.onboardingPermissionsTitle(locale)}</h1>
      <p>{copy.onboardingPermissionsLead(locale)}</p>
      <h2>{copy.onboardingPermissionsGroupCarrier(locale)}</h2>
      <ul>{permissions.filter(({ name }) => name === 'notifications').map(row)}</ul>
      {ofAgents.length > 0 && <><h2>{copy.onboardingPermissionsGroupAgents(locale)}</h2><ul>{ofAgents.map(row)}</ul></>}
    </>
  );
}

function Done({ checks, locale }: Props) {
  const { title, lead } = doneWords(toolRows(useSyncExternalStore(checks.subscribe, checks.state)), locale);
  return (
    <>
      <h1>{title}</h1>
      <p>{lead}</p>
      <p>{copy.onboardingOutlivesTitle(locale)} {copy.onboardingOutlivesDetail(locale)}</p>
      <p>{copy.onboardingMoreServersTitle(locale)}</p>
    </>
  );
}
