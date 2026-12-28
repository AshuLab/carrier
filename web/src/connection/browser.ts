import type { AskMachine } from './machine.ts';
import { closeCodes, type MachineReply } from '../../../src/client/connection/protocol.ts';
import { Disconnected, Refused, type ServiceName } from '../../../src/client/connection/service.ts';
import type { Ended, OpenTransport } from '../../../src/client/connection/transport.ts';

// How a page reaches `carrier web`: the one place that knows of codes, the token and WebSockets.

const tokenKey = 'carrier.token';
const reasons: Record<number, Ended> = {
  [closeCodes.badToken]: 'denied',
  [closeCodes.unknownHost]: 'unknownHost',
  [closeCodes.needsToken]: 'needsToken',
  [closeCodes.blocked]: 'blocked',
  [closeCodes.unreachable]: 'unreachable',
  [closeCodes.noService]: 'noService',
};

/** Changes the code of the link that opened this page for the token, and takes the code out of the address. The token is kept for this address alone, port included, as a cookie would not be. */
export async function takeAccess(): Promise<void> {
  const code = new URLSearchParams(location.hash.slice(1)).get('code');
  if (code === null) return;
  history.replaceState(null, '', location.pathname);
  const reply = await fetch('/access', { method: 'POST', body: JSON.stringify({ code }) });
  if (reply.ok) localStorage.setItem(tokenKey, ((await reply.json()) as { token: string }).token);
}

/** Asks `carrier web` something of the machine it runs on. */
export const askMachine: AskMachine = async (cmd, fields) => {
  let reply: Response;
  try {
    reply = await fetch('/machine', { method: 'POST', headers: { Authorization: `Bearer ${localStorage.getItem(tokenKey) ?? ''}` }, body: JSON.stringify({ ...fields, cmd }) });
  } catch {
    throw new Disconnected('carrier web does not answer');
  }
  if (reply.ok === false) throw new Disconnected(`carrier web answered ${reply.status}`);
  const answer = (await reply.json()) as MachineReply;
  if (answer.ok === false) throw new Refused(answer.error, answer.code, answer.params);
  return answer.data as never;
};

const openAt = (place: string, query: (service: ServiceName) => string = () => ''): OpenTransport => (service, on) => {
  const socket = new WebSocket(`ws://${location.host}${place}/${service}${query(service)}`, ['carrier', `token.${localStorage.getItem(tokenKey) ?? ''}`]);
  socket.onmessage = (event) => on.message(event.data as string);
  socket.onclose = (event) => on.ended(reasons[event.code] ?? 'lost');
  const send = (message: string) => {
    if (socket.readyState === WebSocket.CONNECTING) socket.addEventListener('open', () => socket.send(message), { once: true });
    else socket.send(message);
  };
  return { send, close: () => socket.close() };
};
/** This machine's services. The sessions service is started for this page when it does not run, unless the person does not want that. */
export const openLocal = (startsSessions: () => boolean) => openAt('', (service) => (service === 'sessions' && startsSessions() === false ? '?start=no' : ''));
/** The services of another machine, which `carrier web` reaches. */
export const openHost = (hostId: string) => openAt(`/hosts/${hostId}`);
