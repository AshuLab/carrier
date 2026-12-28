// Nothing an HTML page of an agent does reaches the network, in the real Electron (docs/specs/html-pages.md). Runs with the rest of `app.integration.test.ts`.
import { createSocket } from 'node:dgram';
import { mkdtempSync } from 'node:fs';
import { createServer, type AddressInfo } from 'node:net';
import { afterAll, beforeAll, describe, expect, test } from 'vitest';
import { desktopApp, testMs } from './app.fixture.ts';

const call = (port: number) =>
  `const c = new RTCPeerConnection({ iceServers: [{ urls: 'turn:127.0.0.1:${port}?transport=tcp', username: 'a', credential: 'b' }, { urls: 'stun:127.0.0.1:${port}' }] }); c.createDataChannel('x'); c.createOffer().then((o) => c.setLocalDescription(o))`;
/** Written by a script, with no word in the page that gives it away. */
const inside = (port: number) => JSON.stringify(`<script>${call(port)}</script>`).replaceAll('</', '<\\/');
const quoted = (port: number) => JSON.stringify(`<iframe src${'~'}doc="<script>${call(port)}</script>"></iframe>`).replace('~', '" + "').replaceAll('</', '<\\/');
const newFrame = `const f = document.createElement('iframe'), a = document.createAttribute('src' + 'doc');`;

const ways: Record<string, (to: string, port: number) => string> = {
  picture: (to) => `<img src="${to}">`,
  style: (to) => `<style>@import '${to}'; @font-face { font-family: q; src: url(${to}) } body { font-family: q; background: url(${to}) }</style>x`,
  media: (to) => `<video src="${to}" autoplay></video><object data="${to}"></object><embed src="${to}"><iframe src="${to}"></iframe>`,
  links: (to) => `<link rel="preconnect" href="${to}"><link rel="prefetch" href="${to}"><link rel="preload" as="image" href="${to}"><link rel="modulepreload" href="${to}"><link rel="icon" href="${to}"><link rel="manifest" href="${to}">`,
  speculation: (to) => `<script type="speculationrules">{"prerender":[{"source":"list","urls":["${to}"],"eagerness":"immediate"}]}</script>`,
  requests: (to, port) => `<script>fetch('${to}').catch(() => {}); navigator.sendBeacon('${to}', 'x'); new EventSource('${to}'); new WebSocket('ws://127.0.0.1:${port}')</script>`,
  worker: (to) => `<script>new Worker(URL.createObjectURL(new Blob(["fetch('${to}'); importScripts('${to}')"])))</script>`,
  form: (to) => `<form action="${to}"></form><script>document.forms[0].submit()</script>`,
  click: (to) => `<a id="a" href="${to}" ping="${to}">x</a><a id="b" target="_blank" href="${to}">x</a><script>a.click(); b.click()</script>`,
  popup: (to) => `<script>window.open('${to}')</script>`,
  top: (to) => `<script>try { top.location = '${to}' } catch {}</script>`,
  leave: (to) => `<script>setTimeout(() => (location = '${to}'), 300)</script>`,
  refresh: (to) => `<meta http-equiv="refresh" content="1;url=${to}">`,
  call: (_, port) => `<script>try { ${call(port)} } catch {}</script>`,
  callInScript: (_, port) => `<iframe src="javascript:${call(port)}"></iframe>`,
  callInData: (_, port) => `<iframe src="data:text/html,<script>${call(port)}</script>"></iframe>`,
  callInBlank: (_, port) => `<iframe id="f"></iframe><script>try { const RTCPeerConnection = f.contentWindow.RTCPeerConnection; ${call(port)} } catch {}</script>`,
  callInside: (_, port) => `<iframe srcdoc="<script>${call(port)}</script>"></iframe>`,
  callSet: (_, port) => `<script>const f = document.createElement('iframe'); f['src' + 'doc'] = ${inside(port)}; document.body.append(f)</script>`,
  callAttribute: (_, port) => `<script>const f = document.createElement('iframe'); f.setAttribute('src' + 'doc', ${inside(port)}); document.body.append(f)</script>`,
  callNode: (_, port) => `<script>${newFrame} a.value = ${inside(port)}; try { f.setAttributeNode(a) } catch {} document.body.append(f)</script>`,
  callLate: (_, port) => `<script>${newFrame} f.setAttributeNode(a); document.body.append(f); try { a.value = ${inside(port)} } catch {}</script>`,
  callWritten: (_, port) => `<div id="d"></div><script>d.innerHTML = ${quoted(port)}; document.body.insertAdjacentHTML('beforeend', ${quoted(port)}); d.setHTMLUnsafe(${quoted(port)})</script>`,
  callParsed: (_, port) => `<script>document.body.append(new DOMParser().parseFromString(${quoted(port)}, 'text/html').querySelector('iframe')); document.body.append(document.createRange().createContextualFragment(${quoted(port)}))</script>`,
};

describe.skipIf(process.env.CARRIER_IT_DESKTOP !== '1')('an HTML page of an agent', { timeout: testMs }, () => {
  let desktop: ReturnType<typeof desktopApp>;
  let page: Awaited<ReturnType<typeof desktop.open>>['page'];
  const closers: (() => void)[] = [];
  beforeAll(async () => {
    desktop = desktopApp(mkdtempSync('/tmp/carrier.'));
    ({ page } = await desktop.open());
    await page.until(`document.querySelector('main form') !== null`);
    // draws a page as `HtmlPage` does and keeps what it says
    await page.evaluate(`void (window.draw = (html) => new Promise((resolve) => {
      const frame = Object.assign(document.createElement('iframe'), { src: '/frame', said: [] });
      frame.setAttribute('sandbox', 'allow-scripts');
      addEventListener('message', ({ source, data }) => {
        if (source !== frame.contentWindow) return;
        if (data === 'ready') return frame.contentWindow.postMessage({ html: '<!doctype html><body>' + html + "<script>parent.postMessage('drawn', '*')</script>", measures: true }, '*');
        frame.said.push(data);
        if (data === 'drawn') resolve(frame);
      });
      document.body.append(frame);
    }))`);
  }, testMs);
  afterAll(async () => {
    for (const close of closers) close();
    await desktop.close();
  }, 30_000);

  test('reaches nothing outside, whatever it tries', async () => {
    const reached = new Set<string>();
    const sink = async (name: string) => {
      const server = createServer((socket) => {
        reached.add(name);
        socket.on('error', () => {}).destroy();
      });
      await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve));
      const { port } = server.address() as AddressInfo;
      const calls = createSocket('udp4').on('message', () => reached.add(name));
      await new Promise<void>((resolve) => calls.bind(port, '127.0.0.1', resolve));
      closers.push(() => server.close(), () => calls.close());
      return port;
    };
    for (const [name, way] of Object.entries(ways)) {
      const port = await sink(name);
      expect(await page.evaluate(`draw(${JSON.stringify(way(`http://127.0.0.1:${port}/a`, port))}).then(() => true)`), name).toBe(true);
    }
    const open = await sink('open');
    await page.evaluate(`(() => { ${call(open)} })()`); // Carrier's own page can, so what is not seen did not leave
    await desktop.until(() => reached.has('open'), 'the call that can leave');
    await new Promise((resolve) => setTimeout(resolve, 3000));
    expect([...reached]).toEqual(['open']);
  });

  test('works by itself, says how tall it is and has nothing of Carrier', async () => {
    const said = async (html: string, wanted: string) => {
      await page.evaluate(`draw(${JSON.stringify(html)}).then((frame) => void (window.drawn = frame))`);
      await page.until(`drawn.said.some((one) => ${wanted})`);
    };
    await said(`<div style="height: 333px"></div><style>body { margin: 0 }</style>`, 'one.height === 333');
    await said(`<div id="d"></div><script>d.innerHTML = '<b>x</b>'; eval('1'); parent.postMessage(d.firstChild.tagName, '*')</script>`, `one === 'B'`);
    await said(`<script>let is = ''; try { is += typeof parent.carrierDesktop } catch { is += 'closed ' } try { localStorage.x } catch { is += 'closed' } parent.postMessage(is, '*')</script>`, `one === 'closed closed'`);
  });

  test('a link tells where it goes only when it is clicked, and stays', async () => {
    await page.evaluate(`draw('<a id="a" href="https://example.com/x">x</a><script>a.click(); setTimeout(() => parent.postMessage("after", "*"), 200)</script>').then((frame) => void (window.drawn = frame))`);
    await page.until(`drawn.said.includes('after')`);
    expect(await page.evaluate(`drawn.said.some((one) => typeof one.link === 'string')`)).toBe(false);
    expect(await page.evaluate(`Object.assign(drawn.style, { position: 'fixed', left: 0, top: 0, zIndex: 999, width: '200px', height: '80px' }) !== null`)).toBe(true);
    await desktop.until(async () => {
      for (const type of ['mousePressed', 'mouseReleased']) await page.send('Input.dispatchMouseEvent', { type, x: 12, y: 16, button: 'left', clickCount: 1 }); // again until the hidden window has drawn it there
      return page.evaluate(`drawn.said.some((one) => one.link === 'https://example.com/x')`);
    }, 'the click on the link', 6000);
  });
});
