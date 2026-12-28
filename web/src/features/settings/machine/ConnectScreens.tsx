import { useEffect, useState, useSyncExternalStore } from 'react';
import { Notice } from '@/components/Notice';
import { useAsk } from '@/components/Ask';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { EyeIcon, EyeOffIcon, LinkIcon, LockIcon, TerminalIcon } from '@/components/icons';
import { CopyLine } from '@/components/CopyLine';
import { QrCode } from '@/components/QrCode';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import { Switch } from '@/components/ui/switch';
import type { Sharing } from '../../../../../src/client/connection/protocol.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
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
    <RowGroup title={copy.serverGroupCode(locale)}>
      <div className="flex flex-col items-center gap-3 p-5"><QrCode text={link} label={copy.serverCodeAccessibility(locale)} /><p className="text-center text-xs text-muted-foreground">{copy.serverCodeDetail(locale)}</p></div>
      <Row icon={<LinkIcon />} title={copy.serverCodeLinkTitle(locale)} note={link}><CopyLine isInline hidesText text={link} label={copy.serverCodeLinkTitle(locale)} /></Row>
      <Row icon={<LockIcon />} htmlFor="with-token" title={copy.serverCodeTokenTitle(locale)} detail={copy.serverCodeTokenDetail(locale)} problem={problems.token?.message}>
        <Switch id="with-token" checked={shown !== undefined} onCheckedChange={(on) => (on ? void sharing.token.show() : sharing.token.hide())} />
      </Row>
    </RowGroup>
  );
}

/** The way in with no Tailscale: a tunnel, and the token. */
export function SshScreen({ value, sharing, openSharing }: Props & { /** Where macOS has Remote Login; only the desktop app opens it. */ openSharing?: () => void }) {
  const [host, setHost] = useState(value.ssh.hosts[0]);
  const way = tunnel(value, host);
  const { remoteLogin, tailscale } = value;
  const test = async () => {
    const token = await sharing.tokenToCopy();
    return token && way?.test(token);
  };
  if (way === undefined) return <RowGroup title={copy.serverGroupToken(locale)}><TokenRow sharing={sharing} /></RowGroup>;
  return (
    <>
      <RowGroup title={copy.serverGroupTunnel(locale)}>
        {remoteLogin !== null && (
          <Row icon={<Step at={1} />} tone={remoteLogin ? 'good' : 'attention'} title={copy.serverShareRemoteLoginTitle(locale)} info={copy.serverShareRemoteLoginInfo(locale)} detail={remoteLogin === false ? copy.serverShareRemoteLoginOff(locale) : tailscale.installed && tailscale.state === 'Running' ? copy.serverShareRemoteLoginOnTailscale(locale) : copy.serverShareRemoteLoginOn(locale)}>
            {openSharing && <Button size="sm" variant={remoteLogin ? 'secondary' : 'default'} onClick={openSharing}>{copy.serverShareOpenSharing(locale)}</Button>}
          </Row>
        )}
        <Row icon={<Step at={2} />} title={copy.serverShareSSHTitle(locale)} info={copy.serverShareSSHDetail(locale, { address: way.address, port: way.address.split(':')[1]! })} note={way.command}>
          {value.ssh.hosts.length > 1 && <ChoiceSelect label={copy.serverShareSSHHostName(locale)} value={host} choices={value.ssh.hosts.map((one) => ({ value: one, words: one }))} choose={(next) => setHost(next)} />}
          <CopyLine isInline hidesText text={way.command} />
        </Row>
        <Row icon={<Step at={3} />} title={copy.serverShareSSHAddressTitle(locale)} detail={copy.serverShareSSHAddressDetail(locale)}><CopyLine isInline text={way.address} /></Row>
        <TokenRow sharing={sharing} step={4} />
      </RowGroup>
      <RowGroup title={copy.serverGroupTest(locale)}>
        <Row icon={<TerminalIcon />} title={copy.serverShareTestTitle(locale)} info={copy.serverShareTestInfo(locale)} note={way.test('•••••')}><CopyLine isInline hidesText label={copy.serverShareTestTitle(locale)} text={way.test('•••••')} full={test} /></Row>
      </RowGroup>
    </>
  );
}

const Step = ({ at }: { at: number }) => <span className="font-semibold">{at}</span>;

/** The token, that is on screen only while the person looks at it, and the way to make another one. */
export function TokenRow({ sharing, step, renews }: { sharing: SharingStore; step?: number; renews?: boolean }) {
  const shown = useToken(sharing);
  const { saving, problems } = useSyncExternalStore(sharing.changes.subscribe, sharing.changes.state);
  const ask = useAsk();
  useEffect(() => sharing.token.hide, [sharing]);
  const renew = async () => {
    const said = await ask({ title: copy.serverTokenRenewTitle(locale), detail: copy.serverTokenRenewMessage(locale), action: copy.serverTokenRenewConfirm(locale), destructive: true });
    if (said !== undefined) await sharing.renewToken();
  };
  const show = shown ? copy.serverShareHide(locale) : copy.serverShareShow(locale);
  return (
    <Row icon={step ? <Step at={step} /> : <LockIcon />} title={copy.serverShareTokenTitle(locale)} info={copy.serverShareTokenDetail(locale)} problem={problems.token?.message}>
      <span className="max-w-55 truncate font-mono text-xs text-muted-foreground select-text">{shown?.token ?? '•'.repeat(24)}</span>
      <Button size="icon-sm" variant="ghost" aria-label={show} title={show} onClick={() => (shown ? sharing.token.hide() : void sharing.token.show())}>{shown ? <EyeOffIcon /> : <EyeIcon />}</Button>
      <CopyLine isInline hidesText text="" label={copy.serverShareTokenTitle(locale)} full={sharing.tokenToCopy} />
      {renews && <Button size="sm" variant="secondary" disabled={saving.includes('token')} onClick={() => void renew()}>{copy.serverTokenRenew(locale)}</Button>}
    </Row>
  );
}
