import { CopyLine } from '@/components/CopyLine';
import { Row } from '@/components/Rows';
import { TailscaleMark } from '@/components/TailscaleMark';
import { Button } from '@/components/ui/button';
import type { Sharing } from '../../../../../src/client/connection/protocol.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { sharedAddress, tailscaleState } from '../../../core/machine/sharing.ts';

const locale = navigator.language;
export const isLoopback = ({ listen }: Sharing) => listen === null || listen.host === '::1' || listen.host.startsWith('127.');

/** What Tailscale is missing, or the address the other device adds. */
export function TailscaleRow({ value }: { value: Sharing }) {
  const state = tailscaleState(value);
  const address = value.running && isLoopback(value) === false ? sharedAddress(value) : undefined;
  const words = {
    notInstalled: copy.serverShareTailscaleMissing(locale), signedOut: copy.serverShareTailscaleSignedOut(locale), stopped: copy.serverShareTailscaleStopped(locale),
    running: address !== undefined ? copy.serverShareTailscaleConnected(locale) : value.startup.installed ? copy.serverShareTailscaleNotListeningStartup(locale) : copy.serverShareTailscaleNotListening(locale),
  }[state];
  return (
    <Row icon={<TailscaleMark isOff={state !== 'running'} />} tone={state === 'running' ? 'good' : state === 'notInstalled' ? undefined : 'attention'} title={copy.serverShareTailscaleTitle(locale)} info={copy.serverShareTailscaleFooter(locale)} detail={words}>
      {address && <CopyLine isInline text={address} />}
      {state === 'notInstalled' && <Button size="sm" nativeButton={false} render={<a href="https://tailscale.com/download" target="_blank" rel="noreferrer noopener" />}>{copy.serverShareGetTailscale(locale)}</Button>}
      {(state === 'notInstalled' || state === 'signedOut') && <Button size="sm" variant="secondary" nativeButton={false} render={<a href="https://login.tailscale.com/start" target="_blank" rel="noreferrer noopener" />}>{copy.serverShareTailscaleCreate(locale)}</Button>}
    </Row>
  );
}
