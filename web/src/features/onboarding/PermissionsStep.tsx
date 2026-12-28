import { AccessibilityIcon, BellIcon, HardDriveIcon, MicIcon, MonitorIcon } from '@/components/icons';
import { useSyncExternalStore } from 'react';
import { Row, RowGroup } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { Onboarding, PermissionRow } from '../../core/onboarding/onboarding.ts';
import { permissionName } from './words.ts';

const locale = navigator.language;
const icons = { microphone: MicIcon, accessibility: AccessibilityIcon, notifications: BellIcon, fullDiskAccess: HardDriveIcon, screenRecording: MonitorIcon };

const isOfAgents = ({ name }: PermissionRow) => name === 'fullDiskAccess' || name === 'screenRecording';

/** What the system lets Carrier do, and apart what it lets the agents. */
export function PermissionsStep({ flow }: { flow: Onboarding }) {
  const { permissions } = useSyncExternalStore(flow.subscribe, flow.state);
  if (permissions === undefined) return <Spinner className="self-center" />;
  const row = ({ name, offer }: PermissionRow) => {
    const Icon = icons[name];
    return (
      <Row key={name} icon={<Icon />} title={permissionName(name, locale)} detail={copy.onboardingPermissionDetail(locale, { which: name })}>
        {offer === 'allowed' && <Badge variant="secondary">{copy.dictationStateAllowed(locale)}</Badge>}
        {offer === 'ask' && <Button type="button" variant="outline" size="sm" onClick={() => void flow.ask(name)}>{copy.notificationsAllow(locale)}</Button>}
        {offer === 'openSettings' && <Button type="button" variant="outline" size="sm" onClick={() => flow.openSettings(name)}>{copy.notificationsOpenSystemSettings(locale)}</Button>}
      </Row>
    );
  };
  const [ofCarrier, ofAgents] = [permissions.filter((one) => isOfAgents(one) === false), permissions.filter(isOfAgents)];
  return (
    <>
      <RowGroup title={copy.onboardingPermissionsGroupCarrier(locale)}>{ofCarrier.map(row)}</RowGroup>
      {ofAgents.length > 0 && <RowGroup title={copy.onboardingPermissionsGroupAgents(locale)}>{ofAgents.map(row)}</RowGroup>}
    </>
  );
}
