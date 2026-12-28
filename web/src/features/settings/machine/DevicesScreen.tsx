import { useSyncExternalStore } from 'react';
import { useAsk } from '@/components/Ask';
import { MonitorIcon, OctagonPauseIcon, SmartphoneIcon, SquareTerminalIcon } from '@/components/icons';
import { Problem } from '@/components/Notice';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import type { Sharing } from '../../../../../src/client/connection/protocol.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { isTunnel } from '../../../core/machine/network-map.ts';
import type { SharingStore } from '../../../core/machine/sharing.ts';
import { timeAgoWords } from '../../../core/preferences/time.ts';
import { usePreferences } from '../preference-rows.tsx';
import { TokenRow } from './ConnectScreens.tsx';
import type { SettingsProps } from '../settings-props.ts';

const locale = navigator.language;
type Device = Sharing['devices'][number];
const nameOf = (device: Device) => (isTunnel(device) ? copy.serverDeviceTunnel(locale) : device.name);

/** Who uses this machine, who did, and who cannot. */
export function DevicesScreen({ value: { devices, blocked }, sharing, preferences }: { value: Sharing; sharing: SharingStore; preferences: SettingsProps['preferences'] }) {
  const { saving, problems } = useSyncExternalStore(sharing.changes.subscribe, sharing.changes.state);
  const ask = useAsk();
  const chosen = usePreferences(preferences);
  const ago = (at: number) => timeAgoWords(at, Date.now(), chosen, locale);
  const now = devices.filter(({ connectedAt }) => connectedAt !== null);
  const recent = devices.filter(({ connectedAt }) => connectedAt === null);
  const block = async (device: Device) => {
    const said = await ask({ title: copy.serverBlockTitle(locale, { name: nameOf(device) }), detail: device.token ? copy.serverBlockMessageToken(locale) : copy.serverBlockMessage(locale), action: copy.serverBlockConfirm(locale), destructive: true });
    if (said !== undefined) await sharing.block(device.id);
  };
  const rowOf = (device: Device) => {
    const how = device.token ? copy.serverDeviceToken(locale) : copy.serverDeviceOwn(locale);
    const seen = device.connectedAt === null ? copy.serverDeviceSeen(locale, { how, ago: ago(device.lastSeenAt) }) : copy.serverDeviceSince(locale, { how, ago: ago(device.connectedAt) });
    return (
      <Row key={device.id} icon={isTunnel(device) ? <SquareTerminalIcon /> : ['ios', 'android'].includes(device.os?.toLowerCase() ?? '') ? <SmartphoneIcon /> : <MonitorIcon />} tone={device.connectedAt === null ? undefined : 'good'} title={nameOf(device)} info={isTunnel(device) ? copy.serverDeviceTunnelInfo(locale) : undefined} detail={seen} problem={problems[device.id]?.message}>
        {isTunnel(device) || <Button size="sm" variant="secondary" disabled={saving.includes(device.id)} onClick={() => void block(device)}>{copy.serverDeviceBlock(locale)}</Button>}
      </Row>
    );
  };
  return (
    <>
      <RowGroup title={copy.serverDevicesNow(locale)}>{now.length > 0 ? now.map(rowOf) : <Row title={copy.serverDevicesConnected(locale, { count: 0 })} detail={copy.serverDevicesNowEmpty(locale)} />}</RowGroup>
      {recent.length > 0 && <RowGroup title={copy.serverDevicesRecent(locale)}>{recent.map(rowOf)}</RowGroup>}
      {blocked === null && <Problem>{copy.serverDevicesUnreadable(locale)}</Problem>}
      {blocked !== null && blocked.length > 0 && (
        <RowGroup title={copy.serverDevicesBlocked(locale)}>
          {blocked.map(({ id, name }) => <Row key={id} icon={<OctagonPauseIcon />} tone="bad" title={name} detail={copy.serverDeviceCannotConnect(locale)} problem={problems[id]?.message}><Button size="sm" variant="secondary" disabled={saving.includes(id)} onClick={() => void sharing.allow(id)}>{copy.serverDeviceAllow(locale)}</Button></Row>)}
        </RowGroup>
      )}
      <RowGroup title={copy.serverGroupToken(locale)}><TokenRow sharing={sharing} renews /></RowGroup>
    </>
  );
}
