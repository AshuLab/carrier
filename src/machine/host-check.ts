import { protocolVersion } from '../protocol/messages.ts';
import { MachineRefused } from './refused.ts';

/** Reads who the server at `url` is (`GET /info` of `carrier server`), or says why it cannot be used. The token goes only in the header, and no redirect is followed with it. */
export async function checkHost(url: string, token: string | undefined, timeoutMs = 15_000): Promise<{ serverId: string; version: string }> {
  const noAnswer = new MachineRefused(`${url} does not answer as a Carrier server`, 'host.noAnswer');
  let reply: Response;
  try {
    reply = await fetch(`${url.replace(/^ws/, 'http')}/info`, { redirect: 'error', signal: AbortSignal.timeout(timeoutMs), headers: token === undefined ? {} : { Authorization: `Bearer ${token}` } });
  } catch {
    throw noAnswer;
  }
  const refusal = reply.headers.get('X-Carrier-Refusal');
  if (reply.status === 401) throw new MachineRefused('The server did not accept this machine: it needs its token', token === undefined ? 'host.needsToken' : 'host.wrongToken');
  if (reply.status === 403 && refusal === 'blocked') throw new MachineRefused('The person at that machine blocked this one', 'host.blocked');
  if (reply.status === 503 && refusal === 'unanswered') throw noAnswer;
  if (reply.ok === false) throw new MachineRefused(`The server answered ${reply.status}`, 'host.unexpectedStatus', { status: reply.status });
  const info = (await reply.json().catch(() => undefined)) as { protocol?: unknown; serverId?: unknown; version?: unknown } | undefined;
  if (typeof info?.serverId !== 'string' || typeof info.version !== 'string') throw noAnswer;
  if (info.protocol !== protocolVersion) throw new MachineRefused(`The server is Carrier ${info.version}, which this one cannot talk to`, 'host.otherVersion', { version: info.version });
  return { serverId: info.serverId, version: info.version };
}
