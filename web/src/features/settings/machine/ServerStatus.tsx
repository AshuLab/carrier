import { version } from '../../../../../package.json';
import { useState, useSyncExternalStore } from 'react';
import { useAsk } from '@/components/Ask';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import { Spinner } from '@/components/ui/spinner';
import type { Sharing } from '../../../../../src/client/connection/protocol.ts';
import { LOCAL } from '../../../core/app/hosts.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { uptimeWords, versionWords } from '../../../core/machine/server-line.ts';
import { CarrierMark } from '../../shell/CarrierMark.tsx';
import { usePreferences } from '../preference-rows.tsx';
import type { SettingsProps } from '../settings-props.ts';

const locale = navigator.language;

/** Whether the sessions service of this machine runs, and the way to stop it and start it. */
export function ServerStatus({ hosts, server, preferences, value }: Pick<SettingsProps, 'hosts' | 'server' | 'preferences'> & { value?: Sharing }) {
  const { connection } = hosts.find(LOCAL)!;
  const chosen = usePreferences(preferences);
  const { status, server: found } = useSyncExternalStore(connection.subscribe, connection.state);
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
  const detail = isRunning ? (found ? `${uptimeWords(found.startedAt, Date.now(), chosen, locale)} · ${versionWords(found.version, version, locale)}` : copy.serverDetailRunning(locale)) : isStopping ? copy.serverStatusStopping(locale) : isStopped ? copy.serverDetailStopped(locale) : copy.serverStatusReading(locale);
  return (
    <RowGroup title={copy.serverGroupStatus(locale)}>
      <Row icon={<CarrierMark className="w-5.5 text-primary" />} tone={isRunning ? 'good' : isStopped ? 'bad' : 'attention'} title={copy.serverName(locale)} info={value?.running && value.listen ? detailsOf(value, value.listen) : undefined} detail={<span role="status">{detail}</span>} problem={problem}>
        {isStopping || (isRunning === false && isStopped === false) ? <Spinner /> : isRunning ? <Button size="sm" variant="secondary" onClick={() => void stop()}>{copy.serverStop(locale)}</Button> : <Button size="sm" onClick={server.start}>{copy.serverStart(locale)}</Button>}
      </Row>
    </RowGroup>
  );
}

const detailsOf = ({ pid, version, serverId, tokenFile }: Sharing, { host, port }: NonNullable<Sharing['listen']>) =>
  copy.serverDetails(locale, { pid: String(pid ?? '?'), version: version ?? '?', address: `${host}:${port}`, id: serverId ?? '?', log: `${tokenFile.slice(0, tokenFile.lastIndexOf('/'))}/server/logs/server.log` });
