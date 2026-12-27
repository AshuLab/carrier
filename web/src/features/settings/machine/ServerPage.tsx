import { KeyRoundIcon, MonitorSmartphoneIcon, SmartphoneIcon } from '@/components/icons';
import { useMemo, useSyncExternalStore } from 'react';
import { CopyLine } from '@/components/CopyLine';
import { LinkRow } from '@/components/LinkRow';
import { Row, RowGroup } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Spinner } from '@/components/ui/spinner';
import { Switch } from '@/components/ui/switch';
import { LOCAL } from '../../../core/app/hosts.ts';
import * as copy from '../../../core/copy/copy.generated.ts';
import { toolRows } from '../../../core/machine/checks.ts';
import { sharedAddress, sharingStore, tailscaleState, type SharingStore } from '../../../core/machine/sharing.ts';
import type { Sharing } from '../../../connection/protocol.ts';
import { ToolsStep } from '../../onboarding/ToolsStep.tsx';
import { useResource } from '../../useResource.ts';
import { SwitchRow } from '../preference-rows.tsx';
import type { SettingsProps } from '../settings-props.ts';
import { DevicesScreen } from './DevicesScreen.tsx';
import { MobileScreen, SshScreen } from './ConnectScreens.tsx';

const locale = navigator.language;

/** The server of this machine: whether it runs, who may use it and what it works with. */
export function ServerPage(props: SettingsProps) {
  const { ask, inside: [screen], preferences } = props;
  const sharing = useMemo(() => sharingStore(ask), [ask]);
  const { value, refused } = useResource(sharing);
  if (value && screen === 'mobile') return <MobileScreen value={value} sharing={sharing} />;
  if (value && screen === 'ssh') return <SshScreen value={value} sharing={sharing} />;
  if (value && screen === 'devices') return <DevicesScreen value={value} sharing={sharing} preferences={preferences} />;
  return <FirstScreen {...props} sharing={sharing} value={value} refused={refused?.message} />;
}

function FirstScreen({ hosts, checks, preferences, desktop, startServer, open, sharing, value, refused }: SettingsProps & { sharing: SharingStore; value?: Sharing; refused?: string }) {
  const { connection } = hosts.find(LOCAL)!;
  const { status } = useSyncExternalStore(connection.subscribe, connection.state);
  const { saving, problems } = useSyncExternalStore(sharing.changes.subscribe, sharing.changes.state);
  const rows = toolRows(useResource(checks));
  const isRunning = status === 'connected';
  const isChanging = saving.includes('sharing');
  const isStopped = status === 'noService';
  const connected = value?.devices.filter(({ connectedAt }) => connectedAt !== null).length ?? 0;
  const shared = value === undefined ? undefined : !value.running ? copy.serverShareOff(locale) : isLoopback(value) ? copy.serverShareOnLoopback(locale) : copy.serverShareOnTailscale(locale);
  return (
    <>
      <RowGroup title={copy.serverGroupStatus(locale)}>
        <Row title={copy.serverName(locale)} detail={isRunning ? copy.serverDetailRunning(locale) : isStopped ? copy.serverDetailStopped(locale) : undefined}>
          <Badge variant={isRunning ? 'secondary' : 'outline'} role="status">{isRunning ? copy.serverStatusRunning(locale) : isStopped ? copy.serverStatusStopped(locale) : copy.serverStatusReading(locale)}</Badge>
          {isStopped && <Button size="sm" onClick={startServer}>{copy.serverStart(locale)}</Button>}
        </Row>
      </RowGroup>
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
        {value && <LinkRow icon={<MonitorSmartphoneIcon />} title={copy.serverDevicesTitle(locale)} detail={copy.serverDevicesSubtitle(locale)} value={value.running ? copy.serverDevicesConnected(locale, { count: connected }) : undefined} open={() => open('server/devices')} />}
      </RowGroup>
      <RowGroup title={copy.engineGroupStarting(locale)}>
        <SwitchRow preferences={preferences} name="server.startOnOpen" title={copy.engineServerStartOnOpenTitle(locale)} detail={copy.engineServerStartOnOpenDetail(locale)} />
        {desktop && <SwitchRow preferences={preferences} name="engine.startOnOpen" title={copy.engineStartOnOpenTitle(locale)} detail={copy.engineStartOnOpenDetail(locale)} />}
        <SwitchRow preferences={preferences} name="stop.confirm" title={copy.engineConfirmStopTitle(locale)} detail={copy.engineConfirmStopDetail(locale)} />
      </RowGroup>
      <ToolsStep rows={rows} look={checks.look} />
    </>
  );
}

const isLoopback = ({ listen }: Sharing) => listen === null || listen.host === '::1' || listen.host.startsWith('127.');

/** What Tailscale is missing, or the address the other device adds. */
function TailscaleRow({ value }: { value: Sharing }) {
  const state = tailscaleState(value);
  const address = value.running && isLoopback(value) === false ? sharedAddress(value) : undefined;
  const words = {
    notInstalled: copy.serverShareTailscaleMissing(locale), signedOut: copy.serverShareTailscaleSignedOut(locale), stopped: copy.serverShareTailscaleStopped(locale),
    running: address !== undefined ? copy.serverShareTailscaleConnected(locale) : value.running ? copy.serverShareTailscaleNotListening(locale) : copy.serverShareTailscaleFooter(locale),
  }[state];
  return (
    <Row title={copy.serverShareTailscaleTitle(locale)} detail={words} below={address && <CopyLine text={address} />}>
      {state === 'notInstalled' && <Button size="sm" variant="outline" nativeButton={false} render={<a href="https://tailscale.com/download" target="_blank" rel="noreferrer noopener" />}>{copy.serverShareGetTailscale(locale)}</Button>}
    </Row>
  );
}
