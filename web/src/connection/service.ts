import { protocolVersion, type AudioNotice, type AudioReplies, type AudioRequest, type ChangeNotice, type EngineHello, type EngineReplies, type EngineRequest, type Hello, type Reply, type SessionsReplies, type SessionsRequest, type TextParams } from './protocol.ts';
import { codedWords } from '../core/copy/coded.ts';
import type { Ended, OpenTransport } from './transport.ts';

/** The service said no: `code` and `params` say why, and the message says it in the language of the person, or in the service's English when it has no words for the code. */
export class Refused extends Error {
  readonly code: string | undefined;
  readonly params: TextParams;
  constructor(message: string, code: string | undefined, params: TextParams = {}) {
    super(codedWords(navigator.language, message, code, params));
    this.code = code;
    this.params = params;
  }
}
/** There was no answer: the connection is not there, or ended first. Whether the service did what was asked is not known. */
export class Disconnected extends Error {}

/** What each service is asked and what it answers. */
type Services = {
  sessions: { request: SessionsRequest; replies: SessionsReplies };
  engine: { request: EngineRequest; replies: EngineReplies };
  audio: { request: AudioRequest; replies: AudioReplies };
};
export type ServiceName = keyof Services;
type Fields<Request, Command> = Request extends { cmd: string } ? (Command extends Request['cmd'] ? Omit<Request, 'id' | 'cmd'> : never) : never;
/** Makes one request of a service: its fields and its reply have the types Carrier gives them. */
export type AskOf<Name extends ServiceName> = <Command extends Services[Name]['request']['cmd']>(
  cmd: Command,
  fields: Fields<Services[Name]['request'], Command>,
) => Promise<Command extends keyof Services[Name]['replies'] ? Services[Name]['replies'][Command] : never>;
export type Ask = AskOf<'sessions'>;

/** One open connection to a service: it checks the hello and gives each reply to the request that waits for it. */
export type Service<Name extends ServiceName> = { ask: AskOf<Name>; close(): void };

export function connectService<Name extends ServiceName>(
  name: Name,
  open: OpenTransport,
  on: { ready(hello: Hello | EngineHello): void; changed?(notice: ChangeNotice): void; /** What the audio core says by itself. */ notice?(notice: AudioNotice): void; ended(why: Ended | 'otherVersion'): void },
): Service<Name> {
  const waiting = new Map<number, { resolve(data: never): void; reject(error: Error): void }>();
  let last = 0;
  let over = false;

  const stop = () => {
    over = true;
    for (const { reject } of waiting.values()) reject(new Disconnected('the connection ended'));
    waiting.clear();
  };
  const end = (why: Ended | 'otherVersion') => {
    if (over) return;
    stop();
    on.ended(why);
  };

  const transport = open(name, {
    message: (text) => {
      if (over) return;
      const message = JSON.parse(text) as Hello | EngineHello | ChangeNotice | AudioNotice | Reply;
      if ('event' in message) {
        if (message.event === 'changed') return on.changed?.(message);
        if (message.event !== 'hello') return on.notice?.(message);
        if (message.protocol === protocolVersion) return on.ready(message);
        end('otherVersion');
        return transport.close();
      }
      const request = waiting.get(message.id ?? 0);
      waiting.delete(message.id ?? 0);
      if (message.ok) request?.resolve(message.data as never);
      else request?.reject(new Refused(message.error, message.code, message.params));
    },
    ended: end,
  });

  return {
    ask: (cmd, fields) =>
      new Promise((resolve, reject) => {
        if (over) return reject(new Disconnected('the connection ended'));
        const id = ++last;
        waiting.set(id, { resolve, reject });
        transport.send(JSON.stringify({ ...fields, id, cmd }));
      }),
    close: () => {
      stop();
      transport.close();
    },
  };
}
