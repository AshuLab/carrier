import { useEffect, useSyncExternalStore } from 'react';
import { Row, RowGroup } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { PermissionName, PermissionRow, PermissionState } from '../../core/onboarding/onboarding.ts';
import { permissionName } from '../onboarding/words.ts';
import type { SettingsProps } from './settings-props.ts';

const locale = navigator.language;
const details: Record<PermissionName, string> = {
  microphone: copy.permissionsMicrophoneDetail(locale), accessibility: copy.permissionsAccessibilityDetail(locale), notifications: copy.permissionsNotificationsDetail(locale),
  fullDiskAccess: copy.permissionsFullDiskAccessDetail(locale), screenRecording: copy.permissionsScreenRecordingDetail(locale),
};
const answers: Partial<Record<PermissionState, string>> = { allowed: copy.dictationStateAllowed(locale), denied: copy.dictationStateNotAllowed(locale), notAsked: copy.permissionsNotAsked(locale) };

/** What macOS lets the app do, and apart what it lets the agents. */
export function PermissionsPage({ firstRun }: SettingsProps) {
  const { permissions = [] } = useSyncExternalStore(firstRun.subscribe, firstRun.state);
  useEffect(firstRun.look, [firstRun]); // and again each time the app comes to the front
  const row = ({ name, is }: PermissionRow) => (
    <Row key={name} title={permissionName(name, locale)} detail={details[name]}>
      {answers[is] && <Badge variant={is === 'allowed' ? 'success' : is === 'denied' ? 'warning' : 'secondary'}>{answers[is]}</Badge>}
      {is === 'notAsked' && <Button size="sm" onClick={() => void firstRun.ask(name)}>{copy.notificationsAllow(locale)}</Button>}
      {name === 'accessibility' && is === 'denied' && <Button size="sm" variant="secondary" title={copy.dictationResetHelp(locale)} onClick={firstRun.resetAccessibility}>{copy.dictationReset(locale)}</Button>}
      <Button size="sm" variant="secondary" onClick={() => firstRun.openSettings(name)}>{copy.dictationOpenSystemSettings(locale)}</Button>
    </Row>
  );
  const isOfAgents = ({ name }: PermissionRow) => name === 'fullDiskAccess' || name === 'screenRecording';
  return (
    <>
      <RowGroup title={copy.permissionsGroup(locale)} note={copy.permissionsFooter(locale)}>{permissions.filter((one) => isOfAgents(one) === false).map(row)}</RowGroup>
      <RowGroup title={copy.onboardingPermissionsGroupAgents(locale)}>{permissions.filter(isOfAgents).map(row)}</RowGroup>
    </>
  );
}
