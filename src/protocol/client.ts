import type { TextParams } from '../orchestration/text-params.ts';

/** An `ok: false` reply: its words as the message, and the code and parameters beside them (no code when the service predates the codes). Decide by `code`, print the words. */
export class RequestRefused extends Error {
  readonly code: string | undefined;
  readonly params: TextParams;

  // No parameter properties: Node strips types at runtime and cannot run that syntax.
  constructor(words: string, code?: string, params: TextParams = {}) {
    super(words);
    this.code = code;
    this.params = params;
  }
}

/**
 * The requests of one connection that wait for their reply. `write` sends a line; whoever reads the connection gives each reply to `reply` and calls `drop` when it ends.
 * A request with no reply in `timeoutMs`, or pending or made after `drop`, rejects with `noAnswer()`.
 */
export function requestTable({ write, timeoutMs, noAnswer }: { write: (line: string) => void; timeoutMs: number; noAnswer: () => Error }) {
  const pending = new Map<number, { resolve: (data: unknown) => void; reject: (error: Error) => void; timer: NodeJS.Timeout }>();
  let nextId = 1;
  let dropped = false;
  const take = (id: number) => {
    const entry = pending.get(id);
    if (entry === undefined) return undefined;
    clearTimeout(entry.timer);
    pending.delete(id);
    return entry;
  };
  return {
    request(cmd: string, fields: Record<string, unknown> = {}): Promise<unknown> {
      if (dropped) return Promise.reject(noAnswer());
      return new Promise((resolve, reject) => {
        const id = nextId++;
        const timer = setTimeout(() => take(id)?.reject(noAnswer()), timeoutMs);
        pending.set(id, { resolve, reject, timer });
        write(JSON.stringify({ ...fields, id, cmd }));
      });
    },
    reply(message: { id?: number | null; ok?: unknown; data?: unknown; error?: unknown; code?: unknown; params?: unknown }) {
      // the server answers in order, so a reply without an id (a request it could not read) belongs to the oldest one
      const id = message.id ?? pending.keys().next().value;
      if (id === undefined) return;
      const entry = take(id);
      if (entry === undefined) return;
      if (message.ok === true) return entry.resolve(message.data);
      const params = typeof message.params === 'object' && message.params !== null ? (message.params as TextParams) : {};
      // only text is taken: the reply may be another host's, and turning an object into words can throw
      const words = typeof message.error === 'string' ? message.error : 'refused with no reason';
      entry.reject(new RequestRefused(words, typeof message.code === 'string' ? message.code : undefined, params));
    },
    drop() {
      dropped = true;
      for (const id of [...pending.keys()]) take(id)?.reject(noAnswer());
    },
  };
}
