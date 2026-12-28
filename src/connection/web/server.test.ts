import { mkdirSync, mkdtempSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { request } from 'node:http';
import { createServer, type Server, type Socket } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, expect, test } from 'vitest';
import { WebSocket } from 'ws';
import { webAccess } from './access.ts';
import { startWebServer } from './server.ts';
import { askRunning, readWebState, removeWebState, writeWebState } from './state.ts';

let dir: string;
let access: ReturnType<typeof webAccess>;
let web: Awaited<ReturnType<typeof startWebServer>>;
let service: Server | undefined;
let sockets: Socket[];
let clients: WebSocket[];
let now: number;
let asked: string[];
let started: number;

beforeEach(async () => {
  dir = mkdtempSync(join(tmpdir(), 'web-'));
  sockets = [];
  clients = [];
  now = 0;
  service = undefined;
  mkdirSync(join(dir, 'page', 'assets'), { recursive: true });
  writeFileSync(join(dir, 'page', 'index.html'), '<p>page</p>');
  writeFileSync(join(dir, 'page', 'assets', 'a.js'), '1');
  writeFileSync(join(dir, 'secret.html'), 'secret');
  access = webAccess(() => now);
  asked = [];
  started = 0;
  web = await startWebServer({ port: 0, folder: join(dir, 'page'), access, sockets: { engine: join(dir, 'e.sock'), sessions: join(dir, 's.sock'), audio: join(dir, 'a.sock') }, machine: async (body) => (asked.push(body), { ok: true, data: {} }), starts: { sessions: async () => void (started += 1) }, hosts: () => undefined });
});
afterEach(() => {
  for (const client of clients) client.terminate();
  web.close();
  for (const socket of sockets) socket.destroy();
  service?.close();
  rmSync(dir, { recursive: true, force: true });
});

const here = () => `127.0.0.1:${web.port}`;
const own = () => ({ Origin: `http://${here()}` });

function ask(method: string, path: string, { headers = {}, body }: { headers?: Record<string, string>; body?: string } = {}): Promise<{ status: number; body: string; csp?: string }> {
  return new Promise((resolve, reject) => {
    const req = request({ host: '127.0.0.1', port: web.port, method, path, headers }, (res) => {
      let text = '';
      res.on('data', (chunk) => (text += chunk));
      res.on('end', () => resolve({ status: res.statusCode ?? 0, body: text, csp: res.headers['content-security-policy'] as string | undefined }));
    });
    req.on('error', reject);
    req.end(body);
  });
}

const tokenFor = async (code: string) => JSON.parse((await ask('POST', '/access', { headers: own(), body: JSON.stringify({ code }) })).body).token as string;

/** How a WebSocket ends up: the status it was refused with, the code it was closed with, or its first message. */
function open(protocols: string[], headers: Record<string, string> = own(), path = '/sessions'): Promise<{ refused: number } | { closed: number } | { message: string }> {
  const client = new WebSocket(`ws://${here()}${path}`, protocols, { headers });
  clients.push(client);
  return new Promise((resolve) => {
    client.on('unexpected-response', (_request, response) => resolve({ refused: response.statusCode ?? 0 }));
    client.on('error', () => {});
    client.on('close', (closed) => resolve({ closed }));
    client.on('message', (data) => resolve({ message: String(data) }));
  });
}

async function startService(socketName = 's.sock') {
  service = createServer((socket) => {
    sockets.push(socket);
    socket.on('error', () => {});
    socket.write('{"event":"hello"}\n');
  });
  await new Promise<void>((resolve) => service!.listen(join(dir, socketName), resolve));
}

test('serves the page and nothing outside its folder', async () => {
  const index = await ask('GET', '/');
  expect(index).toMatchObject({ status: 200, body: '<p>page</p>' });
  expect(index.csp).toContain("default-src 'none'");
  expect(await ask('GET', '/assets/a.js')).toMatchObject({ status: 200, body: '1' });
  for (const path of ['/../secret.html', '/%2e%2e/secret.html', '/assets/../../secret.html', '/nothing']) expect((await ask('GET', path)).status, path).toBe(404);
});

test('the document of the HTML pages has a policy of its own, and the page may frame nothing else', async () => {
  const frame = await ask('GET', '/frame');
  expect(frame.status).toBe(200);
  for (const rule of ['sandbox allow-scripts;', "default-src 'none'", "require-trusted-types-for 'script'", `frame-ancestors http://${here()}`]) expect(frame.csp).toContain(rule);
  expect((await ask('GET', '/')).csp).toContain(`frame-src http://${here()}/frame;`);
});

test('a request that names another host is refused, so a name made to resolve here gets nothing', async () => {
  for (const host of ['evil.example', `localhost:${web.port}`]) expect((await ask('GET', '/', { headers: { Host: host } })).status, host).toBe(403);
  expect(await open(['carrier'], { ...own(), Host: `evil.example:${web.port}` })).toEqual({ refused: 403 });
});

test('a code gives the token once, before it expires, and only to this page', async () => {
  const code = access.newCode();
  const body = JSON.stringify({ code });
  for (const headers of [{}, { Origin: 'https://evil.example' }, { Origin: 'http://127.0.0.1:3000' }, { Origin: 'null' }]) expect((await ask('POST', '/access', { headers: headers as Record<string, string>, body })).status).toBe(403);
  expect(access.isToken(await tokenFor(code))).toBe(true);
  expect((await ask('POST', '/access', { headers: own(), body })).status).toBe(401);
  const late = access.newCode();
  now += 2 * 60_000;
  expect((await ask('POST', '/access', { headers: own(), body: JSON.stringify({ code: late }) })).status).toBe(401);
  for (const bad of ['', 'null', '{}', '{"code":1}', 'x'.repeat(5000)]) expect((await ask('POST', '/access', { headers: own(), body: bad })).status).toBe(401);
});

test('only the token of this run, from this page, reaches a service', async () => {
  await startService();
  const token = await tokenFor(access.newCode());
  expect(await open(['carrier', `token.${token}`])).toEqual({ message: '{"event":"hello"}' });
  expect(await open(['carrier'])).toEqual({ closed: 4401 });
  expect(await open(['carrier', `token.${webAccess().newCode()}`])).toEqual({ closed: 4401 });
  expect(await open(['carrier', `token.${token}`], { Origin: 'https://evil.example' })).toEqual({ refused: 403 });
  expect(await open(['carrier', `token.${token}`], {})).toEqual({ refused: 403 });
  expect(await open(['carrier', `token.${token}`], own(), '/other')).toEqual({ refused: 404 });
  expect(sockets).toHaveLength(1);
});

test('a service that is not running closes with its own code', async () => {
  const token = await tokenFor(access.newCode());
  expect(await open(['carrier', `token.${token}`])).toEqual({ closed: 4503 });
});

test('another `carrier web` gets a code with the key in the file, a page does not, and a dead file counts for nothing', async () => {
  const file = join(dir, 'web', 'web.json');
  expect(await askRunning(file)).toBeUndefined();
  writeWebState(file, { port: web.port, key: access.key });
  expect(statSync(file).mode & 0o777).toBe(0o600);
  const asked = await askRunning(file);
  expect(asked?.port).toBe(web.port);
  expect(access.isToken(await tokenFor(asked!.code))).toBe(true);

  const bearer = { Authorization: `Bearer ${access.key}` };
  expect((await ask('POST', '/code', { headers: { ...bearer, ...own() } })).status).toBe(403);
  expect((await ask('POST', '/code')).status).toBe(401);

  removeWebState(file, webAccess().key); // another run's file stays
  expect(readWebState(file)).toBeDefined();
  web.close();
  expect(await askRunning(file)).toBeUndefined();
  removeWebState(file, access.key);
  expect(readWebState(file)).toBeUndefined();
});

test('only this page with its token asks something of the machine', async () => {
  const token = access.redeem(access.newCode())!;
  const bearer = { Authorization: `Bearer ${token}` };
  const machine = (headers: Record<string, string>, body = '{"cmd":"programs"}') => ask('POST', '/machine', { headers, body });
  expect((await machine(bearer)).status).toBe(403); // no origin
  expect((await machine({ ...bearer, Origin: 'http://evil.test' })).status).toBe(403);
  expect((await machine(own())).status).toBe(401);
  expect((await machine({ ...own(), Authorization: `Bearer ${access.key}` })).status).toBe(401);
  expect((await machine({ ...own(), ...bearer }, 'x'.repeat(1024 * 1024 + 1))).status).toBe(413);
  expect(asked).toEqual([]);
  expect(await machine({ ...own(), ...bearer })).toMatchObject({ status: 200, body: '{"ok":true,"data":{}}' });
  expect(asked).toEqual(['{"cmd":"programs"}']);
});

test('a service that does not run is started for the page, unless it says not to', async () => {
  const token = `token.${await tokenFor(access.newCode())}`;
  expect([await open(['carrier', token], own(), '/sessions?start=no'), started]).toEqual([{ closed: 4503 }, 0]);
  expect([await open(['carrier', token]), started]).toEqual([{ closed: 4503 }, 1]);
});

test('another machine is reached only by the id of one in the list, and with the token of this page', async () => {
  const token = await tokenFor(access.newCode());
  const path = '/hosts/0b3c7a4e-5d6f-4a1b-8c9d-0e1f2a3b4c5d/sessions';
  expect(await open(['carrier'], own(), path)).toEqual({ closed: 4401 });
  expect(await open(['carrier', `token.${token}`], own(), path)).toEqual({ closed: 4404 });
  for (const wrong of ['/hosts/evil.example/sessions', `${path}/../x`, path.replace('sessions', 'files')]) expect(await open(['carrier', `token.${token}`], own(), wrong), wrong).toEqual({ refused: 404 });
});

test('the audio core of this machine is joined, and never that of another', async () => {
  await startService('a.sock');
  const token = await tokenFor(access.newCode());
  expect(await open(['carrier', `token.${token}`], own(), '/audio')).toEqual({ message: '{"event":"hello"}' });
  expect(await open(['carrier', `token.${token}`], own(), '/hosts/0b3c7a4e-5d6f-4a1b-8c9d-0e1f2a3b4c5d/audio')).toEqual({ refused: 404 });
});
