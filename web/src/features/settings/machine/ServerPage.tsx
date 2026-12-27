import { GlobeIcon, KeyRoundIcon, MonitorSmartphoneIcon, SmartphoneIcon, TerminalIcon } from '@/components/icons';
import { useMemo, useSyncExternalStore } from 'react';
import { CopyLine } from '@/components/CopyLine';
import { InfoTip } from '@/components/InfoTip';
import { LinkRow } from '@/components/LinkRow';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import { Spinner } from '@/components/ui/spinner';
import { Switch } from '@/components/ui/switch';
import { shownHosts } from '../../../core/app/hosts.ts';
import * as copy from '../../../core/copy/copy.generated.ts';
import { toolRows } from '../../../core/machine/checks.ts';
import { keptState, sharedAddress, sharingStore, tailscaleState, type SharingStore } from '../../../core/machine/sharing.ts';
import type { Sharing } from '../../../connection/protocol.ts';
import { ToolsStep } from '../../onboarding/ToolsStep.tsx';
import { useResource } from '../../useResource.ts';
import { SwitchRow } from '../preference-rows.tsx';
import type { SettingsProps } from '../settings-props.ts';
import { DevicesScreen } from './DevicesScreen.tsx';
import { MobileScreen, SshScreen } from './ConnectScreens.tsx';
import { NetworkMapScreen } from './NetworkMapScreen.tsx';
import { ServerStatus } from './ServerStatus.tsx';

const locale = navigator.language;

const keptWords = { off: copy.serverStartupOff(locale), on: copy.serverStartupOn(locale), waitingForTailscale: copy.serverStartupWaiting(locale), notRunning: copy.serverStartupNotRunning(locale) };

/** The server of this machine: whether it runs, who may use it and what it works with. */
export function ServerPage(props: SettingsProps) {
  const { ask, inside: [screen], preferences } = props;
  const sharing = useMemo(() => sharingStore(ask), [ask]);
  const { value, refused } = useResource(sharing);
  if (value && screen === 'mobile') return <MobileScreen value={value} sharing={sharing} />;
  if (value && screen === 'ssh') return <SshScreen value={value} sharing={sharing} openSharing={props.platform.permissions ? () => props.desktop?.floating.send({ do: 'openSettings', pane: 'sharing' }) : undefined} />;
  if (value && screen === 'map') return <NetworkMapScreen {...props} value={value} sharing={sharing} />;
  if (value && screen === 'devices') return <DevicesScreen value={value} sharing={sharing} preferences={preferences} />;
  return <FirstScreen {...props} sharing={sharing} value={value} refused={refused?.message} />;
}

function FirstScreen({ hosts, checks, preferences, desktop, server, open, sharing, value, refused }: SettingsProps & { sharing: SharingStore; value?: Sharing; refused?: string }) {
  const { hosts: all } = useSyncExternalStore(hosts.subscribe, hosts.state);
  const { saving, problems } = useSyncExternalStore(sharing.changes.subscribe, sharing.changes.state);
  const found = useResource(checks);
  const programs = found.programs === 'noAnswer' ? undefined : found.programs;
  const isChanging = saving.includes('sharing');
  const connected = value?.devices.filter(({ connectedAt }) => connectedAt !== null).length ?? 0;
  const shared = value === undefined ? undefined : !value.running ? copy.serverShareOff(locale) : isLoopback(value) ? copy.serverShareOnLoopback(locale) : copy.serverShareOnTailscale(locale);
  return (
    <>
      <ServerStatus hosts={hosts} server={server} value={value} />
      <RowGroup title={copy.serverGroupShare(locale)} note={copy.serverShareFooter(locale)}>
        <Row htmlFor="sharing" title={copy.serverShareTitle(locale)} detail={isChanging ? copy.serverShareWorking(locale) : shared} problem={problems.sharing?.message ?? refused}>
          {(value === undefined || isChanging) && !refused && <Spinner />}
          <Switch id="sharing" disabled={value === undefined || isChanging} checked={value?.running === true} onCheckedChange={(on) => void (on ? sharing.turnOn() : sharing.turnOff())} />
        </Row>
        {value && <TailscaleRow value={value} />}
        {value?.running && (
          <>
            <LinkRow icon={<SmartphoneIcon />} title={copy.serverMobileTitle(locale)} detail={copy.serverMobileDetail(locale)} value={value.code === null ? copy.serverMobileNeedsTailscale(locale) : undefined} open={() => open('server/mobile')} />
            <LinkRow icon={<KeyRoundIcon />} title={copy.serverSSHTitle(locale)} detail={copy.serverSSHDetail(locale)} open={() => open('server/ssh')} />
          </>
        )}
      </RowGroup>
      {value && (
        <RowGroup title={copy.serverGroupNetwork(locale)}>
          <LinkRow icon={<MonitorSmartphoneIcon />} title={copy.serverDevicesTitle(locale)} detail={copy.serverDevicesSubtitle(locale)} value={value.running ? copy.serverDevicesConnected(locale, { count: connected }) : undefined} open={() => open('server/devices')} />
          <LinkRow icon={<GlobeIcon />} title={copy.serverMapView(locale)} detail={`${copy.serverMapConnected(locale, { count: value.running ? connected : 0 })} · ${copy.serverMapHosts(locale, { count: shownHosts(all).length - 1 })}`} open={() => open('server/map')} />
        </RowGroup>
      )}
      <RowGroup title={copy.engineGroupStarting(locale)}>
        <SwitchRow preferences={preferences} name="server.startOnOpen" title={copy.engineServerStartOnOpenTitle(locale)} detail={copy.engineServerStartOnOpenDetail(locale)} />
        {value?.canKeep && (
          <Row htmlFor="keep" title={<>{copy.serverStartupTitle(locale)}<InfoTip>{copy.serverStartupInfo(locale)}</InfoTip></>} detail={keptWords[keptState(value)]} problem={problems.keep?.message}>
            {saving.includes('keep') && <Spinner />}
            <Switch id="keep" disabled={saving.includes('keep')} checked={value.startup.installed} onCheckedChange={(on) => void sharing.keep(on)} />
          </Row>
        )}
        {desktop && <SwitchRow preferences={preferences} name="engine.startOnOpen" title={copy.engineStartOnOpenTitle(locale)} detail={copy.engineStartOnOpenDetail(locale)} />}
        <SwitchRow preferences={preferences} name="stop.confirm" title={copy.engineConfirmStopTitle(locale)} detail={copy.engineConfirmStopDetail(locale)} />
      </RowGroup>
      <ToolsStep rows={toolRows(found)} look={checks.look}>
        {programs && <SelfRow name="carrier" {...programs.carrier} />}
        {programs?.node && <SelfRow name="node" {...programs.node} />}
      </ToolsStep>
      {programs && <RowGroup title={copy.engineGroupEnvironment(locale)}><Row title="PATH" detail={copy.enginePathDetail(locale)} below={<p className="font-mono text-xs break-all text-muted-foreground">{programs.path}</p>} /></RowGroup>}
    </>
  );
}

const SelfRow = ({ name, path, version }: { name: string; path: string; version: string }) => <Row icon={<TerminalIcon />} title={name} detail={<>{version}<br /><span className="font-mono break-all">{path}</span></>} />;

const isLoopback = ({ listen }: Sharing) => listen === null || listen.host === '::1' || listen.host.startsWith('127.');

/** What Tailscale is missing, or the address the other device adds. */
function TailscaleRow({ value }: { value: Sharing }) {
  const state = tailscaleState(value);
  const address = value.running && isLoopback(value) === false ? sharedAddress(value) : undefined;
  const words = {
    notInstalled: copy.serverShareTailscaleMissing(locale), signedOut: copy.serverShareTailscaleSignedOut(locale), stopped: copy.serverShareTailscaleStopped(locale),
    running: address !== undefined ? copy.serverShareTailscaleConnected(locale) : value.running ? (value.startup.installed ? copy.serverShareTailscaleNotListeningStartup(locale) : copy.serverShareTailscaleNotListening(locale)) : copy.serverShareTailscaleFooter(locale),
  }[state];
  return (
    <Row title={copy.serverShareTailscaleTitle(locale)} detail={words} below={address && <CopyLine text={address} />}>
      {state === 'notInstalled' && <Button size="sm" variant="outline" nativeButton={false} render={<a href="https://tailscale.com/download" target="_blank" rel="noreferrer noopener" />}>{copy.serverShareGetTailscale(locale)}</Button>}
      {(state === 'notInstalled' || state === 'signedOut') && <Button size="sm" variant="outline" nativeButton={false} render={<a href="https://login.tailscale.com/start" target="_blank" rel="noreferrer noopener" />}>{copy.serverShareTailscaleCreate(locale)}</Button>}
    </Row>
  );
}
