import { connect } from 'node:net';
import { socketPathFits } from '../../connection/local/socket-path.ts';
import { requestTable } from '../../protocol/client.ts';
import { protocolVersion, type EngineHello, type Hello } from '../../protocol/messages.ts';

export { RequestRefused as ControlRefused } from '../../protocol/client.ts';

/** Why there is no usable Carrier behind a socket path: nothing listens, it does not answer, or it speaks another protocol. */
export type Unreachable = 'not-running' | 'no-answer' | 'incompatible';

export class ControlUnreachable extends Error {
  readonly reason: Unreachable;
  /** For 'incompatible': the protocol the hello announced, when it announced one. */
  readonly protocol: unknown;

  // No parameter properties: Node strips types at runtime and cannot run that syntax.
  constructor(reason: Unreachable, protocol?: unknown) {
    super(reason);
    this.reason = reason;
    this.protocol = protocol;
  }
}

export type CarrierClient<H extends Hello = EngineHello> = {
  /** Read when connecting: protocol, version (and the capabilities of an engine). */
  hello: H;
  /** The `data` of the reply that carries this request's id; an `ok: false` reply rejects with a `ControlRefused`. */
  request(cmd: string, fields?: Record<string, unknown>): Promise<unknown>;
  close(): void;
};

// Errors that mean no Carrier is listening there; any other one (a permission, say) is a socket that did not answer.
const nobodyListening = new Set(['ENOENT', 'ECONNREFUSED', 'ENOTSOCK', 'ENAMETOOLONG']);

/** What a command says when the hello it read is of another protocol: which side is older when it can tell, and how the running process is stopped, which no protocol blocks. */
export const protocolMismatch = (error: ControlUnreachable, running: string, stop: string) => {
  const theirs = error.protocol;
  if (typeof theirs !== 'number') return `The ${running} that is running does not speak this carrier's protocol (${protocolVersion}). Stop it with ${stop}, then start it again.`;
  const side = theirs < protocolVersion ? 'older' : 'newer';
  const advice = theirs < protocolVersion ? `Stop it with ${stop}, then start it again.` : `Upgrade carrier, or stop it with ${stop} and start it again.`;
  return `The ${running} that is running is ${side} than this carrier (protocol ${String(theirs)}, this carrier speaks ${protocolVersion}). ${advice}`;
};

/**
 * Connects to a running Carrier's control socket and reads its hello. `timeoutMs` bounds the hello and each request.
 * `anyProtocol` accepts a hello of any protocol, for what must reach an older process still running after an upgrade: stopping it.
 * Rejects with a `ControlUnreachable`; the path is never tried when it does not fit the socket limit.
 */
export function connectControl<H extends Hello = EngineHello>(path: string, { timeoutMs = 5000, anyProtocol = false }: { timeoutMs?: number; anyProtocol?: boolean } = {}): Promise<CarrierClient<H>> {
  if (socketPathFits(path).fits === false) return Promise.reject(new ControlUnreachable('not-running'));
  return new Promise((resolve, reject) => {
    const socket = connect(path);
    socket.setEncoding('utf8');
    const table = requestTable({ write: (line) => socket.write(`${line}\n`), timeoutMs, noAnswer: () => new ControlUnreachable('no-answer') });
    let hello: H | undefined;
    let buffer = '';

    const helloTimer = setTimeout(() => fail('no-answer'), timeoutMs);
    const fail = (reason: Unreachable, protocol?: unknown) => {
      clearTimeout(helloTimer);
      socket.destroy();
      reject(new ControlUnreachable(reason, protocol));
    };
    const onLine = (line: string) => {
      let message: any;
      try {
        message = JSON.parse(line);
      } catch {
        return hello === undefined ? fail('incompatible') : undefined;
      }
      if (hello === undefined) {
        if (message?.event !== 'hello' || (anyProtocol === false && message.protocol !== protocolVersion)) return fail('incompatible', message?.event === 'hello' ? message.protocol : undefined);
        clearTimeout(helloTimer);
        hello = message as H;
        return resolve({ hello, request: table.request, close: () => socket.destroy() });
      }
      table.reply(message);
    };

    socket.on('data', (chunk: string) => {
      buffer += chunk;
      for (let end = buffer.indexOf('\n'); end >= 0; end = buffer.indexOf('\n')) {
        const line = buffer.slice(0, end);
        buffer = buffer.slice(end + 1);
        onLine(line);
      }
    });
    socket.on('error', (error: NodeJS.ErrnoException) => {
      if (hello === undefined) fail(nobodyListening.has(error.code ?? '') ? 'not-running' : 'no-answer');
    });
    socket.on('close', () => {
      if (hello === undefined) return fail('no-answer');
      table.drop();
    });
  });
}
