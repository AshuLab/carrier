import { z } from 'zod';
import { HostUnreachable, openRemoteSocket, type HostTarget } from '../connection/outbound/remote-socket.ts';
import { requestTable } from '../protocol/client.ts';
import { protocolVersion } from '../protocol/messages.ts';
import type { ChangeNotice } from './changes.ts';

export { HostUnreachable, type HostTarget, type UnreachableReason } from '../connection/outbound/remote-socket.ts';
export { RequestRefused } from '../protocol/client.ts';

const word = z.string().max(4096);
/** A notice of another host is external input: one of another shape is dropped. */
const noticeShape: z.ZodType<ChangeNotice> = z.discriminatedUnion('topic', [
  z.object({ event: z.literal('changed'), topic: z.literal('sessions'), rev: z.number() }),
  z.object({ event: z.literal('changed'), topic: z.literal('session'), sessionId: word, cursor: z.number() }),
  z.object({ event: z.literal('changed'), topic: z.literal('offers'), rev: word }),
  z.object({ event: z.literal('changed'), topic: z.literal('projects'), rev: word }),
  z.object({ event: z.literal('changed'), topic: z.literal('engineConfig'), rev: word }),
  z.object({ event: z.literal('changed'), topic: z.literal('files'), sessionId: word }),
]);

/** One connection to the sessions service of another host. */
export type HostConnection = {
  /** The other server's id and version, as its `GET /info` says them. */
  serverId: string;
  version: string;
  /** The `data` of the reply. Rejects with a `RequestRefused` for an `ok: false` one, and with a `HostUnreachable` when no reply can come. */
  request(cmd: string, fields?: Record<string, unknown>): Promise<unknown>;
  /** Resolves when the connection ends, whoever ended it. */
  closed: Promise<void>;
  close(): void;
};

/** The port to another host. `notice` receives what a `subscribe` request asks for. Rejects with a `HostUnreachable`. */
export type ConnectHost = (target: HostTarget, notice?: (notice: ChangeNotice) => void) => Promise<HostConnection>;

/** The real port, over the remote connection of the other host. `timeoutMs` bounds each step of connecting; a request may be slow (one that starts agents), and a dead connection is the heartbeat's to notice (ADR 0111). */
export const hostConnector =
  ({ timeoutMs = 15_000, requestTimeoutMs = 60_000, heartbeatMs = 10_000 }: { timeoutMs?: number; requestTimeoutMs?: number; heartbeatMs?: number } = {}): ConnectHost =>
  async (target, notice) => {
    let greeted = false;
    let greet!: () => void;
    let fail!: (error: HostUnreachable) => void;
    const hello = new Promise<void>((resolve, reject) => ([greet, fail] = [resolve, reject]));
    hello.catch(() => {}); // it can fail before it is awaited

    const table = requestTable({ write: (line) => socket.send(line), timeoutMs: requestTimeoutMs, noAnswer: () => new HostUnreachable('unreachable') });
    const receive = (text: string) => {
      let message: any;
      try {
        message = JSON.parse(text);
      } catch {
        return fail(new HostUnreachable('incompatible'));
      }
      if (greeted === false) {
        if (message?.event !== 'hello' || message.protocol !== protocolVersion) return fail(new HostUnreachable('incompatible'));
        greeted = true;
        return greet();
      }
      if (message?.event === 'changed') {
        const heard = noticeShape.safeParse(message);
        if (heard.success) notice?.(heard.data);
        return;
      }
      if (typeof message === 'object' && message !== null) table.reply(message);
    };

    const socket = await openRemoteSocket({ ...target, message: receive, timeoutMs, heartbeatMs });
    void socket.closed.then(() => {
      fail(new HostUnreachable('down')); // only heard before the hello: the service closed without one
      table.drop();
    });
    const timer = setTimeout(() => fail(new HostUnreachable('unreachable')), timeoutMs);
    try {
      await hello;
    } catch (error) {
      socket.close();
      throw error;
    } finally {
      clearTimeout(timer);
    }
    return { serverId: socket.serverId, version: socket.version, request: table.request, closed: socket.closed, close: socket.close };
  };
