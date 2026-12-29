import type { ReactNode } from 'react';
import { BoxIcon, HardDriveIcon, MonitorIcon, ServerIcon } from '@/components/icons';
import { EmptyState } from '@/components/EmptyState';
import { Row, RowGroup } from '@/components/Rows';
import type { SessionsReplies } from '../../../../../src/client/connection/protocol.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { useScreenTitle } from '../screen-title.ts';

const locale = navigator.language;
type Server = SessionsReplies['providers']['servers'][number];
export const serverNames = { lmstudio: 'LM Studio', ollama: 'Ollama' };
export const serverIcons = { ollama: <ServerIcon />, lmstudio: <MonitorIcon /> };
export const serverWords = ({ running, models }: Server) => (running === false ? copy.providersNotRunning(locale) : models.length === 0 ? copy.providersNoModelLoaded(locale) : copy.providersServerRunning(locale, { count: models.length }));

/** A program that runs models on this machine, with the ones it has. */
export function ServerScreen({ server, again }: { server: Server; again: ReactNode }) {
  const { kind, running, models } = server;
  const name = serverNames[kind];
  useScreenTitle(name, serverWords(server));
  return (
    <>
      {running && models.length > 0 ? (
        <RowGroup title={copy.providersGroupModels(locale)} note={copy.providersModelsFooter(locale)}>{models.map((model) => <Row key={model} title={<span className="font-mono text-xs">{model}</span>} />)}</RowGroup>
      ) : (
        <RowGroup><EmptyState className="min-h-64" icon={running ? <BoxIcon /> : <HardDriveIcon />} title={running ? copy.providersNoModelLoaded(locale) : copy.providersServerStopped(locale, { server: name })} line={running ? copy.providersServerNoModelLine(locale, { server: name }) : copy.providersServerStoppedLine(locale, { server: name })} /></RowGroup>
      )}
      {again}
    </>
  );
}
