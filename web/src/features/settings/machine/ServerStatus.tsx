import { useState, useSyncExternalStore } from 'react';
import { useAsk } from '@/components/Ask';
import { InfoTip } from '@/components/InfoTip';
import { Row, RowGroup } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Spinner } from '@/components/ui/spinner';
import type { Sharing } from '../../../connection/protocol.ts';
import { LOCAL } from '../../../core/app/hosts.ts';
import * as copy from '../../../core/copy/copy.generated.ts';
import type { SettingsProps } from '../settings-props.ts';

const locale = navigator.language;

/** Whether the sessions service of this machine runs, and the way to stop it and start it. */
export function ServerStatus({ hosts, server, value }: Pick<SettingsProps, 'hosts' | 'server'> & { value?: Sharing }) {
  const { connection } = hosts.find(LOCAL)!;
  const { status } = useSyncExternalStore(connection.subscribe, connection.state);
  const question = useAsk();
  const [isStopping, setStopping] = useState(false);
  const [problem, setProblem] = useState<string>();
  const isRunning = status === 'connected' && isStopping === false;
  const isStopped = status === 'noService';
  const stop = async () => {
    setProblem(undefined);
    if ((await question({ title: copy.serverStopTitle(locale), detail: copy.serverStopMessage(locale), action: copy.serverStopConfirm(locale), destructive: true })) === undefined) return;
    setStopping(true);
    await server.stop().catch(() => setProblem(copy.serverStopFailed(locale)));
    setStopping(false);
  };
  return (
    <RowGroup title={copy.serverGroupStatus(locale)}>
      <Row title={<>{copy.serverName(locale)}{value?.running && value.listen && <InfoTip>{detailsOf(value, value.listen)}</InfoTip>}</>} detail={isRunning ? copy.serverDetailRunning(locale) : isStopped ? copy.serverDetailStopped(locale) : undefined} problem={problem}>
        <Badge variant={isRunning ? 'secondary' : 'outline'} role="status">{isRunning ? copy.serverStatusRunning(locale) : isStopped ? copy.serverStatusStopped(locale) : copy.serverStatusReading(locale)}</Badge>
        {isStopping && <Spinner />}
        {isRunning && <Button size="sm" variant="outline" onClick={() => void stop()}>{copy.serverStop(locale)}</Button>}
        {isStopped && <Button size="sm" onClick={server.start}>{copy.serverStart(locale)}</Button>}
      </Row>
    </RowGroup>
  );
}

const detailsOf = ({ pid, version, serverId, tokenFile }: Sharing, { host, port }: NonNullable<Sharing['listen']>) =>
  copy.serverDetails(locale, { pid: String(pid ?? '?'), version: version ?? '?', address: `${host}:${port}`, id: serverId ?? '?', log: `${tokenFile.slice(0, tokenFile.lastIndexOf('/'))}/server/logs/server.log` });
