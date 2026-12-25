import { z } from 'zod';
import { MachineRefused } from './refused.ts';
import type { cleanupServers } from './requests.ts';

export type CleanupServer = (typeof cleanupServers)[number];
/** Always this machine: what is dictated goes nowhere else (ADR 0030). */
const bases: Record<CleanupServer, string> = { lmStudio: 'http://127.0.0.1:1234', ollama: 'http://127.0.0.1:11434' };
const LIST_MS = 3000;
const ANSWER_MS = 30_000;

const modelList = z.object({ data: z.array(z.object({ id: z.string() })) });
const completion = z.object({ choices: z.array(z.object({ message: z.object({ content: z.string() }) })).min(1) });

/** The model servers of this machine, by the API that both speak: the prompt as the system's message and the text as the person's. */
export function localCleanup(at: Record<CleanupServer, string> = bases) {
  const failure = (code: string, server: CleanupServer, message: string, params = {}) => new MachineRefused(message, `cleanup.${code}`, { server, ...params });
  const ask = async <Reply>(server: CleanupServer, path: string, reply: z.ZodType<Reply>, wait: number, body?: object): Promise<Reply> => {
    let answered: Response;
    let text: string;
    try {
      answered = await fetch(`${at[server]}${path}`, { redirect: 'error', signal: AbortSignal.timeout(wait), ...(body && { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) }) });
      text = await answered.text();
    } catch (error) {
      if ((error as Error).name === 'TimeoutError') throw failure('timeout', server, 'The model did not answer in time');
      throw failure('serverDown', server, 'The model server is not running');
    }
    if (answered.status === 404 && body) throw failure('noModel', server, 'The model server does not have that model');
    if (answered.ok === false) throw failure('status', server, `The model server answered ${answered.status}`, { status: answered.status });
    try {
      return reply.parse(JSON.parse(text));
    } catch {
      throw failure('badReply', server, 'The model server answered something else'); // never what: it can quote what was dictated
    }
  };
  return {
    models: async (server: CleanupServer): Promise<string[]> => (await ask(server, '/v1/models', modelList, LIST_MS)).data.map(({ id }) => id),
    run: async ({ server, model, prompt, text }: { server: CleanupServer; model: string; prompt: string; text: string }): Promise<string> => {
      const messages = [{ role: 'system', content: prompt }, { role: 'user', content: text }];
      const { choices } = await ask(server, '/v1/chat/completions', completion, ANSWER_MS, { model, messages, stream: false });
      const cleaned = choices[0]!.message.content.trim();
      if (cleaned === '') throw failure('empty', server, 'The model answered nothing');
      return cleaned;
    },
  };
}
export type Cleanup = ReturnType<typeof localCleanup>;
