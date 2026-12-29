import { useMemo, useSyncExternalStore } from 'react';
import { EmptyState } from '@/components/EmptyState';
import { GlobeIcon, PlugIcon, SmartphoneIcon, SquareTerminalIcon, TerminalIcon, UsersIcon } from '@/components/icons';
import { LinkRow } from '@/components/LinkRow';
import { Row, RowGroup } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Spinner } from '@/components/ui/spinner';
import { Switch } from '@/components/ui/switch';
import { shownHosts, type Host } from '../../../core/app/hosts.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { programsSummary } from '../../../core/machine/checks.ts';
import { keptState, sharingStore, type SharingStore } from '../../../core/machine/sharing.ts';
import type { Sharing } from '../../../../../src/client/connection/protocol.ts';
import { useResource } from '../../useResource.ts';
import { SwitchRow } from '../preference-rows.tsx';
import { useScreenTitle } from '../screen-title.ts';
import type { SettingsProps } from '../settings-props.ts';
import { DevicesScreen } from './DevicesScreen.tsx';
import { MobileScreen, SshScreen } from './ConnectScreens.tsx';
import { NetworkMapScreen } from './NetworkMapScreen.tsx';
import { ProgramsScreen } from './ProgramsScreen.tsx';
import { ServerStatus } from './ServerStatus.tsx';
import { isLoopback, TailscaleRow } from './TailscaleRow.tsx';

const locale = navigator.language;

const keptWords = { off: copy.serverStartupOff(locale), on: copy.serverStartupOn(locale), waitingForTailscale: copy.serverStartupWaiting(locale), notRunning: copy.serverStartupNotRunning(locale) };

/** The server of this machine: whether it runs, who may use it and what it works with. */
export function ServerPage(props: SettingsProps) {
  const { ask, inside: [screen], preferences, hosts, checks } = props;
  const sharing = useMemo(() => sharingStore(ask), [ask]);
  const { value, refused } = useResource(sharing);
  const { hosts: all } = useSyncExternalStore(hosts.subscribe, hosts.state);
  const programs = programsSummary(useResource(checks)).words;
  const titles: Record<string, [title: string, detail?: string]> = {
    mobile: [copy.serverMobileTitle(locale), copy.serverMobileDetail(locale)], ssh: [copy.serverSSHTitle(locale), copy.serverSSHSubtitle(locale)], devices: [copy.serverDevicesTitle(locale), copy.serverDevicesSubtitle(locale)],
    map: [copy.serverMapTitle(locale), value && mapSummary(value, all)], programs: [copy.engineGroupPrograms(locale), programs],
  };
  const [title, detail] = (screen && titles[screen]) || [];
  useScreenTitle(title, detail);
  if (screen === 'programs') return <ProgramsScreen checks={checks} />;
  if (value && (screen === 'mobile' || screen === 'ssh') && value.running === false) return <RowGroup><EmptyState icon={<PlugIcon />} title={copy.serverShareOff(locale)} line={copy.serverShareFooter(locale)}><Button size="sm" onClick={() => void sharing.turnOn()}>{copy.serverShareTitle(locale)}</Button></EmptyState></RowGroup>;
  if (value && screen === 'mobile') return <MobileScreen value={value} sharing={sharing} />;
  if (value && screen === 'ssh') return <SshScreen value={value} sharing={sharing} openSharing={props.platform.permissions ? () => props.desktop?.floating.send({ do: 'openSettings', pane: 'sharing' }) : undefined} />;
  if (value && screen === 'map') return <NetworkMapScreen {...props} value={value} sharing={sharing} />;
  if (value && screen === 'devices') return <DevicesScreen value={value} sharing={sharing} preferences={preferences} />;
  return <FirstScreen {...props} sharing={sharing} value={value} refused={refused?.message} />;
}

function FirstScreen({ hosts, checks, preferences, server, open, sharing, value, refused }: SettingsProps & { sharing: SharingStore; value?: Sharing; refused?: string }) {
  const { hosts: all } = useSyncExternalStore(hosts.subscribe, hosts.state);
  const { saving, problems } = useSyncExternalStore(sharing.changes.subscribe, sharing.changes.state);
  const programs = programsSummary(useResource(checks));
  const isChanging = saving.includes('sharing');
  const connected = value?.devices.filter(({ connectedAt }) => connectedAt !== null).length ?? 0;
  const shared = value === undefined ? copy.serverStatusReading(locale) : !value.running ? copy.serverShareOff(locale) : isLoopback(value) ? copy.serverShareOnLoopback(locale) : copy.serverShareOnTailscale(locale);
  return (
    <>
      <ServerStatus hosts={hosts} server={server} preferences={preferences} value={value} />
      <RowGroup title={copy.serverGroupStartup(locale)}>
        <SwitchRow preferences={preferences} name="server.startOnOpen" title={copy.engineServerStartOnOpenTitle(locale)} detail={copy.engineServerStartOnOpenDetail(locale)} />
        {value?.canKeep && (
          <Row htmlFor="keep" title={copy.serverStartupTitle(locale)} info={copy.serverStartupInfo(locale)} detail={keptWords[keptState(value)]} problem={problems.keep?.message}>
            {saving.includes('keep') && <Spinner />}
            <Switch id="keep" disabled={saving.includes('keep')} checked={value.startup.installed} onCheckedChange={(on) => void sharing.keep(on)} />
          </Row>
        )}
      </RowGroup>
      <RowGroup title={copy.serverGroupShare(locale)}>
        <Row htmlFor="sharing" title={copy.serverShareTitle(locale)} info={copy.serverShareFooter(locale)} detail={isChanging ? copy.serverShareWorking(locale) : shared} problem={problems.sharing?.message ?? refused}>
          {(value === undefined || isChanging) && !refused && <Spinner />}
          <Switch id="sharing" disabled={value === undefined || isChanging} checked={value?.running === true} onCheckedChange={(on) => void (on ? sharing.turnOn() : sharing.turnOff())} />
        </Row>
      </RowGroup>
      {value?.running && (
        <>
          <RowGroup title={copy.serverGroupTailscale(locale)} action={<Badge variant="info">{copy.serverShareRecommended(locale)}</Badge>}>
            <TailscaleRow value={value} />
            <LinkRow icon={<SmartphoneIcon />} title={copy.serverMobileTitle(locale)} detail={value.code === null ? copy.serverMobileNeedsTailscale(locale) : copy.serverMobileDetail(locale)} open={() => open('server/mobile')} />
          </RowGroup>
          <RowGroup title={copy.serverGroupSSH(locale)}><LinkRow icon={<SquareTerminalIcon />} title={copy.serverSSHTitle(locale)} detail={copy.serverSSHDetail(locale)} open={() => open('server/ssh')} /></RowGroup>
        </>
      )}
      {value && (
        <RowGroup title={copy.serverGroupNetwork(locale)}>
          <LinkRow icon={<UsersIcon />} title={copy.serverDevicesTitle(locale)} detail={copy.serverDevicesConnected(locale, { count: value.running ? connected : 0 })} open={() => open('server/devices')} />
          <LinkRow icon={<GlobeIcon />} title={copy.serverMapView(locale)} detail={mapSummary(value, all)} open={() => open('server/map')} />
        </RowGroup>
      )}
      <RowGroup title={copy.serverGroupTools(locale)}>
        <LinkRow icon={<TerminalIcon />} title={copy.engineGroupPrograms(locale)} detail={programs.words} open={() => open('server/programs')} value={programs.words && <Badge variant={programs.needsAttention ? 'warning' : 'success'}>{programs.needsAttention ? copy.serverProgramsNeedsAttention(locale) : copy.onboardingToolState(locale, { which: 'ready' })}</Badge>} />
      </RowGroup>
    </>
  );
}

const mapSummary = ({ running, devices }: Sharing, hosts: Host[]) => `${copy.serverMapConnected(locale, { count: running ? devices.filter(({ connectedAt }) => connectedAt !== null).length : 0 })} · ${copy.serverMapHosts(locale, { count: shownHosts(hosts).length - 1 })}`;
