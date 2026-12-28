import { useEffect, useState, useSyncExternalStore } from 'react';
import { Row, RowGroup } from '@/components/Rows';
import { tintOf, isColor } from '@/components/tones';
import { Button } from '@/components/ui/button';
import type { Sharing } from '../../../../../src/client/connection/protocol.ts';
import { hostColors } from '../../../core/app/host-choices.ts';
import { LOCAL, shownHosts, type Hosts } from '../../../core/app/hosts.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { incomingOf, isTunnel, networkMap, type Machine, type MapHost } from '../../../core/machine/network-map.ts';
import { sharedAddress, type SharingStore } from '../../../core/machine/sharing.ts';
import { statusOf } from '../../../core/sessions/rows.ts';
import { timeAgoWords } from '../../../core/preferences/time.ts';
import { usePreferences } from '../preference-rows.tsx';
import type { SettingsProps } from '../settings-props.ts';
import { NetworkMapDrawing, type MachineLook } from './NetworkMapDrawing.tsx';

const locale = navigator.language;
const here = copy.serversThisMac(locale);

/** The other machines as the map needs them, read again when one of them says something. */
function useMapHosts(hosts: Hosts): MapHost[] {
  const others = shownHosts(useSyncExternalStore(hosts.subscribe, hosts.state).hosts).filter(({ id }) => id !== LOCAL);
  const [, look] = useState(0);
  useEffect(() => {
    const leave = hosts.state().hosts.flatMap(({ connection, sessions }) => [connection, sessions].map((one) => one.subscribe(() => look((count) => count + 1))));
    return () => leave.forEach((end) => end());
  }, [hosts, others.length]);
  return others.map(({ id, record, connection, sessions }) => {
    const { status } = connection.state();
    const doing = sessions.state().sessions.map(statusOf);
    return {
      id, name: record!.name, url: record!.url, isDown: ['connecting', 'connected', 'otherVersion', 'noService'].includes(status) === false,
      working: doing.filter((is) => is === 'working').length, needsYou: doing.filter((is) => is === 'needsYou').length,
    };
  });
}

/** Who uses this machine and what it uses, and what is known of the one that is pressed. */
export function NetworkMapScreen({ value, sharing, hosts, preferences, open }: SettingsProps & { value: Sharing; sharing: SharingStore }) {
  const chosen = usePreferences(preferences);
  const [picked, pick] = useState<string>();
  // with sharing off nobody is connected, whatever was seen before; the ones kept out still are
  const map = networkMap({ devices: value.running ? value.devices : [], blocked: value.blocked }, useMapHosts(hosts));
  const machine = [...map.left, ...map.right, ...map.bottom].find(({ id }) => id === picked);
  const colors = hostColors(chosen['sidebar.hostColors']);
  const ago = (at: number) => timeAgoWords(at, Date.now(), chosen, locale);
  const lookOf = (one: Machine): MachineLook => {
    const color = colors.get(one.id);
    return { name: nameOf(one), note: noteOf(one, ago), icon: one.host && hosts.find(one.id)?.record?.icon, tint: isColor(color) ? tintOf(color) : undefined };
  };
  return (
    <>
      <RowGroup title={copy.serverGroupMap(locale)} note={copy.serverMapFoot(locale)}>
        <NetworkMapDrawing map={map} isShared={value.running} picked={machine?.id} pick={pick} lookOf={lookOf} more={(side) => open(side === 'left' ? 'server/devices' : 'hosts')} />
      </RowGroup>
      {machine ? <Facts machine={machine} sharing={sharing} open={open} /> : (
        <RowGroup title={here}>
          <Fact title={copy.serverMapFactOthers(locale)} value={value.running ? copy.serverMapFactAllowed(locale) : copy.serverMapFactNotAllowed(locale)} />
          {value.running && <Fact title={copy.serverMapFactAddress(locale)} value={sharedAddress(value)} />}
        </RowGroup>
      )}
    </>
  );
}

const nameOf = ({ host, device, blocked }: Machine) => host?.name ?? (device ? (isTunnel(device) ? copy.serverDeviceTunnel(locale) : device.name) : (blocked?.name ?? ''));

const hostNote = ({ isDown, working, needsYou }: MapHost) =>
  isDown ? copy.serversReachUnreachable(locale) : [working > 0 && copy.serverMapWorking(locale, { count: working }), needsYou > 0 && copy.serverMapNeedsYou(locale, { count: needsYou })].filter(Boolean).join(' · ') || copy.serverMapIdle(locale);

/** Under its name: what goes on in a host, and since when a device is here. */
function noteOf({ host, device, blocked }: Machine, ago: (at: number) => string): string {
  if (host) return hostNote(host);
  if (blocked || device === undefined) return copy.serverMapBlocked(locale);
  if (device.connectedAt === null) return copy.serverMapSeen(locale, { ago: ago(device.lastSeenAt) });
  return [isTunnel(device) ? '' : 'Tailscale', ago(device.connectedAt)].filter(Boolean).join(' · ');
}

/** Who sees whose sessions: access goes one way, and a line alone does not say it. */
function accessWords(machine: Machine): string {
  const [name, incoming] = [nameOf(machine), incomingOf(machine)];
  if (machine.host === undefined) return incoming === 'blocked' ? copy.serverMapSaysBlocked(locale, { name }) : incoming === 'seen' ? copy.serverMapSaysSeen(locale, { name }) : copy.serverMapSaysIn(locale, { name, mac: here });
  return incoming === 'blocked' ? copy.serverMapSaysOutBlocked(locale, { mac: here, name }) : incoming === undefined ? copy.serverMapSaysOut(locale, { mac: here, name }) : copy.serverMapSaysBoth(locale, { name, mac: here });
}

const Fact = ({ title, value }: { title: string; value?: string }) => <Row title={title}><span className="truncate text-xs text-muted-foreground select-text">{value}</span></Row>;

function Facts({ machine, sharing, open }: { machine: Machine; sharing: SharingStore; open: SettingsProps['open'] }) {
  const { saving, problems } = useSyncExternalStore(sharing.changes.subscribe, sharing.changes.state);
  const { device, blocked, host } = machine;
  return (
    <RowGroup title={nameOf(machine)}>
      <Row title={copy.serverMapFactAccess(locale)} detail={accessWords(machine)} />
      {device && <Fact title={copy.serverMapFactIn(locale)} value={isTunnel(device) ? copy.serverDeviceTunnel(locale) : `Tailscale · ${device.token ? copy.serverDeviceToken(locale) : copy.serverDeviceOwn(locale)}`} />}
      {device && (isTunnel(device) ? (
        <Row title={copy.serverMapStop(locale)} detail={copy.serverDeviceTunnelInfo(locale)}><Button size="sm" variant="secondary" onClick={() => open('server/devices')}>{copy.serverDevicesTitle(locale)}</Button></Row>
      ) : <Row title={copy.serverMapStop(locale)} problem={problems[device.id]?.message}><Button size="sm" variant="secondary" disabled={saving.includes(device.id)} onClick={() => void sharing.block(device.id)}>{copy.serverDeviceBlock(locale)}</Button></Row>)}
      {blocked && <Row title={copy.serverMapLetIn(locale)} problem={problems[blocked.id]?.message}><Button size="sm" variant="secondary" disabled={saving.includes(blocked.id)} onClick={() => void sharing.allow(blocked.id)}>{copy.serverDeviceAllow(locale)}</Button></Row>}
      {host && <Fact title={copy.serverMapFactOut(locale)} value={host.url} />}
      {host && (host.isDown
        ? <Row title={copy.serverMapFactState(locale)} detail={copy.serversReachUnreachable(locale)}><Button size="sm" variant="secondary" onClick={() => open(`hosts/${encodeURIComponent(host.id)}`)}>{copy.serverMapOpenHosts(locale)}</Button></Row>
        : <Fact title={copy.serverMapFactSessions(locale)} value={hostNote(host)} />)}
    </RowGroup>
  );
}
