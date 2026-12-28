import type { OpenTransport } from '../../connection/transport.ts';

type Request = { id: number; cmd: string; [field: string]: unknown };

/**
 * A service a test plays by hand: each connection opened, what was asked on it and what to say back.
 * One opened while another of its service is up is of a single slow request: its request is asked and answered with the ones of the other.
 */
export function fakeService() {
  const opened: ReturnType<typeof connection>[] = [];
  const up = new Map<string, ReturnType<typeof connection>>();
  /** The requests of the connections apart, by the number they have here. */
  const apart = new Map<number, (message: object) => void>();
  const slow = new Map<string, Parameters<OpenTransport>[1][]>();
  const connection = (on: Parameters<OpenTransport>[1]) => {
    const sent: Request[] = [];
    const say = (message: unknown) => on.message(JSON.stringify(message));
    const answer = (id: number, message: object) => (apart.get(id) ?? ((mine: object) => say({ id, ...mine })))(message);
    return {
      sent,
      say,
      hello: (protocol = 3) => say({ event: 'hello', protocol, pid: 1, startedAt: 0, version: '1.0.0' }),
      end: on.ended,
      /** The oldest request of that kind not answered yet. */
      take: (cmd: string): Request => {
        const at = sent.findIndex((request) => request.cmd === cmd);
        if (at < 0) throw new Error(`no ${cmd} was asked; there is ${sent.map((request) => request.cmd).join(', ') || 'nothing'}`);
        return sent.splice(at, 1)[0]!;
      },
      reply: async (request: Request, data: unknown) => {
        answer(request.id, { ok: true, data });
        await settled();
      },
      refuse: async (request: Request, code: string) => {
        answer(request.id, { ok: false, error: code, code, params: {} });
        await settled();
      },
    };
  };
  const open: OpenTransport = (service, on) => {
    const main = up.get(service);
    if (main !== undefined) {
      slow.set(service, [...(slow.get(service) ?? []), on]);
      const send = (text: string) => {
        const request = JSON.parse(text) as Request;
        const id = 1000 + apart.size;
        apart.set(id, (message) => on.message(JSON.stringify({ id: request.id, ...message })));
        main.sent.push({ ...request, id });
      };
      return { send, close: () => {} };
    }
    const down = () => void (up.get(service) === one && up.delete(service));
    /** What ends it is that the service is gone, and with it the connections apart. */
    const ended: typeof on.ended = (why) => {
      down();
      for (const other of slow.get(service)?.splice(0) ?? []) other.ended(why);
      on.ended(why);
    };
    const one = connection({ ...on, ended });
    up.set(service, one);
    opened.push(one);
    return { send: (text) => void one.sent.push(JSON.parse(text) as Request), close: down };
  };
  return { open, opened };
}

/** Lets every promise that can go on do so. */
export const settled = async () => {
  for (let turn = 0; turn < 50; turn++) await Promise.resolve();
};

/** The browser's storage, in a map. */
export function fakeMemory() {
  const kept = new Map<string, string>();
  return { getItem: (key: string) => kept.get(key) ?? null, setItem: (key: string, value: string) => void kept.set(key, value), removeItem: (key: string) => void kept.delete(key) };
}
