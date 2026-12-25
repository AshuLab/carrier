import type { Ended, OpenTransport } from './transport.ts';

// How a page reaches `carrier web`: the one place that knows of codes, the token and WebSockets.

const tokenKey = 'carrier.token';
const reasons: Record<number, Ended> = { 4401: 'denied', 4503: 'noService' }; // `closeCodes` of src/connection/web/server.ts

/** Changes the code of the link that opened this page for the token, and takes the code out of the address. The token is kept for this address alone, port included, as a cookie would not be. */
export async function takeAccess(): Promise<void> {
  const code = new URLSearchParams(location.hash.slice(1)).get('code');
  if (code === null) return;
  history.replaceState(null, '', location.pathname);
  const reply = await fetch('/access', { method: 'POST', body: JSON.stringify({ code }) });
  if (reply.ok) localStorage.setItem(tokenKey, ((await reply.json()) as { token: string }).token);
}

export const openWebSocket: OpenTransport = (service, on) => {
  const socket = new WebSocket(`ws://${location.host}/${service}`, ['carrier', `token.${localStorage.getItem(tokenKey) ?? ''}`]);
  socket.onmessage = (event) => on.message(event.data as string);
  socket.onclose = (event) => on.ended(reasons[event.code] ?? 'lost');
  return { send: (message) => socket.send(message), close: () => socket.close() };
};
