import { useSyncExternalStore } from 'react';
import { Row, RowGroup } from '@/components/Rows';
import { Alert, AlertDescription } from '@/components/ui/alert';
import { Button } from '@/components/ui/button';
import type { Sharing } from '../../../connection/protocol.ts';
import * as copy from '../../../core/copy/copy.generated.ts';
import type { SharingStore } from '../../../core/machine/sharing.ts';
import { timeAgoWords } from '../../../core/preferences/time.ts';
import { usePreferences } from '../preference-rows.tsx';
import type { SettingsProps } from '../settings-props.ts';

const locale = navigator.language;
type Device = Sharing['devices'][number];
/** Everyone who comes in through a tunnel, who has no address of their own and so cannot be blocked one by one. */
const isTunnel = ({ address }: Device) => address === null || address === '::1' || address.startsWith('127.');

/** Who uses this machine, who did, and who cannot. */
export function DevicesScreen({ value: { devices, blocked }, sharing, preferences }: { value: Sharing; sharing: SharingStore; preferences: SettingsProps['preferences'] }) {
  const { saving, problems } = useSyncExternalStore(sharing.changes.subscribe, sharing.changes.state);
  const chosen = usePreferences(preferences);
  const ago = (at: number) => timeAgoWords(at, Date.now(), chosen, locale);
  const now = devices.filter(({ connectedAt }) => connectedAt !== null);
  const recent = devices.filter(({ connectedAt }) => connectedAt === null);
  const rowOf = (device: Device) => {
    const how = device.token ? copy.serverDeviceToken(locale) : copy.serverDeviceOwn(locale);
    const seen = device.connectedAt === null ? copy.serverDeviceSeen(locale, { how, ago: ago(device.lastSeenAt) }) : copy.serverDeviceSince(locale, { how, ago: ago(device.connectedAt) });
    return (
      <Row key={device.id} title={isTunnel(device) ? copy.serverDeviceTunnel(locale) : device.name} detail={<>{seen}{isTunnel(device) && <><br />{copy.serverDeviceTunnelInfo(locale)}</>}</>} problem={problems[device.id]?.message}>
        {isTunnel(device) || <Button size="sm" variant="outline" disabled={saving.includes(device.id)} onClick={() => void sharing.block(device.id)}>{copy.serverDeviceBlock(locale)}</Button>}
      </Row>
    );
  };
  return (
    <>
      <RowGroup title={copy.serverDevicesNow(locale)}>{now.length > 0 ? now.map(rowOf) : <p className="px-4 py-3 text-sm text-muted-foreground">{copy.serverDevicesNowEmpty(locale)}</p>}</RowGroup>
      {recent.length > 0 && <RowGroup title={copy.serverDevicesRecent(locale)}>{recent.map(rowOf)}</RowGroup>}
      {blocked === null && <Alert variant="destructive"><AlertDescription>{copy.serverDevicesUnreadable(locale)}</AlertDescription></Alert>}
      {blocked !== null && blocked.length > 0 && (
        <RowGroup title={copy.serverDevicesBlocked(locale)}>
          {blocked.map(({ id, name }) => <Row key={id} title={name} detail={copy.serverDeviceCannotConnect(locale)} problem={problems[id]?.message}><Button size="sm" variant="outline" disabled={saving.includes(id)} onClick={() => void sharing.allow(id)}>{copy.serverDeviceAllow(locale)}</Button></Row>)}
        </RowGroup>
      )}
    </>
  );
}
