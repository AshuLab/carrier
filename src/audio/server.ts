import { createScopedLogger } from '@ashulab/universal-logger';
import { openLocalListener } from '../connection/local/listener.ts';
import { socketPathFits } from '../connection/local/socket-path.ts';
import { protocolVersion, refused, type Hello, type Reply } from '../protocol/messages.ts';
import { version } from '../protocol/version.ts';
import { AudioRefused } from './refused.ts';
import { audioRequest } from './requests.ts';
import type { audioService } from './service.ts';

const log = createScopedLogger('audio');

const MAX_LINE_BYTES = 1024 * 1024;

type Client = ReturnType<ReturnType<typeof audioService>['connect']>;

async function answer(line: string, client: Client, stopAfterReply: () => void): Promise<Reply> {
  let value: unknown;
  try {
    value = JSON.parse(line);
  } catch {
    return refused(null, 'request.invalidJson', 'invalid JSON');
  }
  const parsed = audioRequest.safeParse(value);
  if (parsed.success === false) {
    // the id is echoed only when it is a valid one, so the client can match the error
    const given = (value as { id?: unknown } | null)?.id;
    return refused(typeof given === 'number' && Number.isSafeInteger(given) && given >= 0 ? given : null, 'request.invalid', 'invalid request');
  }
  const request = parsed.data;
  if (request.cmd === 'stop') {
    stopAfterReply();
    return { id: request.id, ok: true };
  }
  try {
    return { id: request.id, ok: true, data: await client.handle(request) };
  } catch (error) {
    if (error instanceof AudioRefused) return refused(request.id, error.code, error.message, error.params);
    log.error(`${request.cmd} failed`, error);
    return refused(request.id, 'request.internal', 'internal error');
  }
}

/**
 * Opens the socket of the audio core. The caller holds its lock. Unlike the sessions service's, replies leave as they are ready, matched by `id`:
 * what is heard must not wait behind a model that loads or a text that is said.
 */
export async function startAudioServer({ path, startedAt, service, stop, clients }: { path: string; startedAt: number; service: ReturnType<typeof audioService>; stop: () => Promise<void>; clients: { joined(): void; left(): void } }): Promise<{ close: () => void }> {
  const { fits, bytes } = socketPathFits(path);
  if (fits === false) throw new Error(`${path} is ${bytes} bytes, too long for a socket; use a shorter CARRIER_HOME`);
  const hello: Hello = { event: 'hello', protocol: protocolVersion, pid: process.pid, startedAt, version };
  return openLocalListener({
    path,
    name: 'audio',
    maxLineBytes: MAX_LINE_BYTES,
    hello,
    connect: (connection) => {
      clients.joined();
      const send = (message: unknown, written?: () => void) => {
        if (connection.destroyed === false) connection.send(message, written);
      };
      const client = service.connect(send);
      return {
        line: (line) => {
          // `stop`: the reply is flushed first, then the shutdown runs
          let afterReply: (() => void) | undefined;
          void answer(line, client, () => void (afterReply = () => void stop().catch((error) => log.error('stop failed', error)))).then((reply) => send(reply, afterReply));
        },
        closed: () => {
          client.close();
          clients.left();
        },
      };
    },
  });
}
