import { createServer } from 'node:http';
import type { AddressInfo } from 'node:net';
import { expect, test } from 'vitest';
import { WebSocket, WebSocketServer } from 'ws';
import { openRemote } from './remote.ts';

test('the hello of a host that comes with the answer to the upgrade waits for the join', async () => {
  const server = createServer();
  const wss = new WebSocketServer({ noServer: true });
  server.on('upgrade', (request, socket, head) => {
    socket.cork(); // the upgrade and the hello leave in one write
    wss.handleUpgrade(request, socket, head, (client) => client.send('hello'));
    socket.uncork();
  });
  await new Promise<void>((done) => server.listen(0, '127.0.0.1', done));
  try {
    const upstream = await openRemote({ url: `ws://127.0.0.1:${(server.address() as AddressInfo).port}` }, 'sessions');
    if (upstream instanceof WebSocket === false) throw new Error(upstream);
    await new Promise((done) => setTimeout(done, 20));
    const heard = new Promise((done) => upstream.once('message', (data) => done(String(data))));
    upstream.resume();
    expect(await heard).toBe('hello');
    upstream.terminate();
  } finally {
    server.close();
  }
}, 5000);
