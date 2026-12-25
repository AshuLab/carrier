import type { OpenTransport } from '../../connection/transport.ts';

type Request = { id: number; cmd: string; [field: string]: unknown };

/** A service a test plays by hand: each connection opened, what was asked on it and what to say back. */
export function fakeService() {
  const opened: ReturnType<typeof connection>[] = [];
  const connection = (on: Parameters<OpenTransport>[1]) => {
    const sent: Request[] = [];
    const say = (message: unknown) => on.message(JSON.stringify(message));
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
        say({ id: request.id, ok: true, data });
        await settled();
      },
      refuse: async (request: Request, code: string) => {
        say({ id: request.id, ok: false, error: code, code, params: {} });
        await settled();
      },
    };
  };
  const open: OpenTransport = (_service, on) => {
    const one = connection(on);
    opened.push(one);
    return { send: (text) => void one.sent.push(JSON.parse(text) as Request), close: () => {} };
  };
  return { open, opened };
}

/** Lets every promise that can go on do so. */
export const settled = async () => {
  for (let turn = 0; turn < 50; turn++) await Promise.resolve();
};
