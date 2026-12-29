import { useSyncExternalStore } from 'react';
import { Notice } from '@/components/Notice';
import { Button } from '@/components/ui/button';
import { LOCAL, type Host } from '../../core/app/hosts.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';

const locale = navigator.language;

/** Why what is on screen cannot be trusted or changed now: its host does not answer. */
export function HostNotice({ host: { id, connection }, startServer }: { host: Host; startServer: () => void }) {
  const { status } = useSyncExternalStore(connection.subscribe, connection.state);
  if (status === 'connected') return null;
  if (status === 'connecting') return <p role="status" id="connecting" className="sr-only">{copy.webConnecting(locale)}</p>;
  return (
    <Notice className="shrink-0 rounded-none border-x-0 border-t-0" action={status === 'noService' && id === LOCAL && <Button size="xs" variant="outline" onClick={startServer}>{copy.serverStart(locale)}</Button>}>
      {copy.webHostStatus(locale, { which: status === 'lost' ? 'other' : status })}
    </Notice>
  );
}
