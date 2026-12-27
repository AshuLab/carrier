import { useSyncExternalStore } from 'react';
import { Alert, AlertAction, AlertDescription } from '@/components/ui/alert';
import { Button } from '@/components/ui/button';
import { LOCAL, type Host } from '../../core/app/hosts.ts';
import type { HostStatus } from '../../core/host/host.ts';

const words: Record<Exclude<HostStatus, 'connected' | 'connecting'>, string> = {
  denied: 'This page has no access. Run `carrier web` again to open it.',
  unknownHost: 'This host is not in the list any more.',
  needsToken: 'This host did not accept its token.',
  blocked: 'This host blocked this machine.',
  unreachable: 'This host does not answer. Trying again…',
  noService: 'The sessions service is not running. Trying again…',
  lost: 'Carrier does not answer. Is `carrier web` running? Trying again…',
  otherVersion: 'This page is from another version of Carrier. Reload it.',
};

/** Why what is on screen cannot be trusted or changed now: its host does not answer. */
export function HostNotice({ host: { id, connection }, startServer }: { host: Host; startServer: () => void }) {
  const { status } = useSyncExternalStore(connection.subscribe, connection.state);
  if (status === 'connected') return null;
  if (status === 'connecting') return <p role="status" id="connecting" className="sr-only">Connecting…</p>;
  return (
    <Alert className="shrink-0 rounded-none border-x-0 border-t-0">
      <AlertDescription>{words[status]}</AlertDescription>
      {status === 'noService' && id === LOCAL && <AlertAction><Button size="xs" variant="outline" onClick={startServer}>Start the sessions service</Button></AlertAction>}
    </Alert>
  );
}
