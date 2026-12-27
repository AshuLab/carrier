import { useEffect, useState, useSyncExternalStore } from 'react';
import { Notice } from '@/components/Notice';
import { useAsk } from '@/components/Ask';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { InfoTip } from '@/components/InfoTip';
import { CopyLine } from '@/components/CopyLine';
import { QrCode } from '@/components/QrCode';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import { Switch } from '@/components/ui/switch';
import type { Sharing } from '../../../connection/protocol.ts';
import * as copy from '../../../core/copy/copy.generated.ts';
import { tunnel, type SharingStore } from '../../../core/machine/sharing.ts';

const locale = navigator.language;
type Props = { value: Sharing; sharing: SharingStore };
const useToken = (sharing: SharingStore) => useSyncExternalStore(sharing.token.subscribe, sharing.token.state).shown;

/** The code a phone scans. The token goes in it only when the person asks, and leaves with the screen. */
export function MobileScreen({ value: { code }, sharing }: Props) {
  const shown = useToken(sharing);
  const { problems } = useSyncExternalStore(sharing.changes.subscribe, sharing.changes.state);
  useEffect(() => sharing.token.hide, [sharing]);
  if (code === null) return <Notice>{copy.serverCodeLoopback(locale)}</Notice>;
  const link = shown?.link ?? code.link;
  return (
    <>
      <RowGroup title={copy.serverCodeTitle(locale)} note={copy.serverCodeDetail(locale)}>
        <div className="flex justify-center p-6"><QrCode text={link} label={copy.serverCodeAccessibility(locale)} /></div>
        <Row title={copy.serversAddressTitle(locale)} below={<CopyLine text={code.address} />} />
        <Row title={copy.serverCodeLinkTitle(locale)} below={<CopyLine text={link} label={copy.serverCodeLinkTitle(locale)} />} />
        <Row htmlFor="with-token" title={copy.serverCodeTokenTitle(locale)} detail={copy.serverCodeTokenDetail(locale)} problem={problems.token?.message}>
          <Switch id="with-token" checked={shown !== undefined} onCheckedChange={(on) => (on ? void sharing.token.show() : sharing.token.hide())} />
        </Row>
      </RowGroup>
    </>
  );
}

/** The way in with no Tailscale: a tunnel, and the token. */
export function SshScreen({ value, sharing, openSharing }: Props & { /** Where macOS has Remote Login; only the desktop app opens it. */ openSharing?: () => void }) {
  const [host, setHost] = useState(value.ssh.hosts[0]);
  const shown = useToken(sharing);
  const { saving, problems } = useSyncExternalStore(sharing.changes.subscribe, sharing.changes.state);
  const ask = useAsk();
  useEffect(() => sharing.token.hide, [sharing]);
  const way = tunnel(value, host);
  const { remoteLogin, tailscale } = value;
  const test = async () => {
    const token = await sharing.tokenToCopy();
    return token && way?.test(token);
  };
  const renew = async () => {
    const said = await ask({ title: copy.serverTokenRenewTitle(locale), detail: copy.serverTokenRenewMessage(locale), action: copy.serverTokenRenewConfirm(locale), destructive: true });
    if (said !== undefined) await sharing.renewToken();
  };
  return (
    <>
      {way && (
        <RowGroup title={copy.serverGroupTunnel(locale)} note={copy.serverSSHSubtitle(locale)}>
          {remoteLogin !== null && <Row title={<>{copy.serverShareRemoteLoginTitle(locale)}<InfoTip>{copy.serverShareRemoteLoginInfo(locale)}</InfoTip></>} detail={remoteLogin === false ? copy.serverShareRemoteLoginOff(locale) : tailscale.installed && tailscale.state === 'Running' ? copy.serverShareRemoteLoginOnTailscale(locale) : copy.serverShareRemoteLoginOn(locale)}>{openSharing && <Button size="sm" variant={remoteLogin ? 'outline' : 'default'} onClick={openSharing}>{copy.serverShareOpenSharing(locale)}</Button>}</Row>}
          {value.ssh.hosts.length > 1 && <Row title={copy.serverGroupNetwork(locale)}><ChoiceSelect label={copy.serverGroupNetwork(locale)} value={host} choices={value.ssh.hosts.map((one) => ({ value: one, words: one }))} choose={(next) => setHost(next)} /></Row>}
          <Row title={copy.serverGroupTunnel(locale)} below={<CopyLine text={way.command} />} />
          <Row title={copy.serversAddressTitle(locale)} below={<CopyLine text={way.address} />} />
        </RowGroup>
      )}
      <RowGroup title={copy.serverGroupToken(locale)}>
        <Row title={copy.serverShareTokenTitle(locale)} detail={copy.serverShareTokenDetail(locale)} problem={problems.token?.message} below={shown && <CopyLine text={shown.token} label={copy.serverShareTokenTitle(locale)} />}>
          <Button size="sm" variant="outline" onClick={() => (shown ? sharing.token.hide() : void sharing.token.show())}>{shown ? copy.serverShareHide(locale) : copy.serverShareShow(locale)}</Button>
          <Button size="sm" variant="outline" disabled={saving.includes('token')} onClick={() => void renew()}>{copy.serverTokenRenew(locale)}</Button>
        </Row>
      </RowGroup>
      {way && <RowGroup title={copy.serverGroupTest(locale)}><Row title={<>{copy.serverShareTestTitle(locale)}<InfoTip>{copy.serverShareTestInfo(locale)}</InfoTip></>} below={<CopyLine label={copy.serverShareTestTitle(locale)} text={way.test('•••••')} full={test} />} /></RowGroup>}
    </>
  );
}
