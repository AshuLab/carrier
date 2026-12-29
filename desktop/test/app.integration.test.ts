// The real Electron on the real `carrier web`, hidden, over a throwaway Carrier folder.
// CARRIER_IT_DESKTOP=1 runs it; it needs `pnpm build:web`, `pnpm --filter ./desktop build` and, on Linux, a display (xvfb-run).
// CARRIER_IT_DESKTOP_APP=<program> tries a packed app with the Carrier inside it instead (scripts/check-desktop.sh).
import { execFileSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { afterAll, beforeAll, describe, expect, test } from 'vitest';
import { desktopApp, testMs } from './app.fixture.ts';

/** The page at the new session, with its Carrier answering. Only the notice over the page is about that: the new session has its own, as on a machine with no agents. */
const connected = `document.querySelector('textarea') !== null && document.querySelector('[data-slot=sidebar-inset] > [data-slot=alert], #connecting') === null`;
const press = (words: string) => `[...document.querySelectorAll('button')].find(({ innerText }) => innerText.trim().startsWith('${words}')).click()`;

describe.skipIf(process.env.CARRIER_IT_DESKTOP !== '1')('the desktop app', { timeout: testMs }, () => {
  let desktop: ReturnType<typeof desktopApp>;
  let app: Awaited<ReturnType<typeof desktop.open>>;
  beforeAll(async () => {
    desktop = desktopApp(mkdtempSync('/tmp/carrier.')); // short: a Unix socket's path has a limit
    app = await desktop.open();
    await app.page.until(`document.querySelector('main form button[type=button]') !== null`); // the first run: "Skip for now"
    expect(await app.page.evaluate(connected)).toBe(false);
    await app.page.evaluate(`document.querySelector('main form button[type=button]').click()`);
    await app.page.until(connected);
  }, testMs);
  afterAll(() => desktop.close(), 30_000);

  test('the page has nothing of Node and goes nowhere else', async () => {
    expect(await app.page.evaluate(`[typeof process, typeof require, typeof module].join()`)).toBe('undefined,undefined,undefined');
    expect(await app.page.evaluate(`window.open('file:///etc/hosts') === null`)).toBe(true);
    expect(await app.page.evaluate(`window.open('about:blank') === null`)).toBe(true);
    const before = await app.page.evaluate('location.href');
    await app.page.evaluate(`void (location.href = 'file:///etc/hosts')`);
    await app.page.evaluate(`void (location.href = 'data:text/html,hello')`);
    await new Promise((resolve) => setTimeout(resolve, 500));
    expect(await app.page.evaluate('location.href')).toBe(before);
    const asks = (media: string) => app.page.evaluate(`navigator.mediaDevices.getUserMedia({ ${media}: true }).then((stream) => (stream.getTracks().forEach((track) => track.stop()), 'given'), (error) => error.name)`);
    expect([await asks('audio'), await asks('video')]).toEqual(['given', 'NotAllowedError']);
  });

  test('a call is seen over the other apps while the page is not in sight, as big as what it says', async () => {
    // nothing is downloaded nor opened: the call waits where it asks, and the answer is no
    await app.page.evaluate(`Object.defineProperty(document, 'visibilityState', { configurable: true, get: () => 'hidden' }); document.dispatchEvent(new Event('visibilitychange'))`);
    const [start, end] = [`document.querySelector('button[aria-label="Call Carrier"]')`, `document.querySelector('button[aria-label="Hang up"], button[aria-label="Close"]')`];
    await app.page.evaluate(`${start}.click()`);
    await app.page.until(`${end} !== null`);
    await app.page.until(`window.carrierDesktop.ask('floatingSpot').then((is) => /^[01][.]\\d+,bottom,0$/.test(is))`);
    await app.page.evaluate(`document.querySelector('[role=alertdialog] button[type=button]')?.click()`);
    await app.page.evaluate(`${end}?.click()`);
    await app.page.until(`${start} !== null && window.carrierDesktop.ask('floatingSpot').then((is) => is === '')`);
    await app.page.evaluate(`delete document.visibilityState; document.dispatchEvent(new Event('visibilitychange'))`);
    await app.page.evaluate(`document.querySelector('button[aria-label="New session"]').click()`);
    await app.page.until(connected);
  });

  test('the page has one window over the other apps, which it draws, and says where it is', async () => {
    const spot = `window.carrierDesktop.ask('floatingSpot')`;
    expect(await app.page.evaluate(spot)).toBe('');
    expect(await app.page.evaluate(`(window.over = window.open('about:blank', 'carrier.floating')).document.body.append('here'), over.document.body.innerText`)).toBe('here');
    await app.page.evaluate(`window.carrierDesktop.send({ do: 'float', at: 'bottom', width: 300, height: 80 })`);
    await app.page.until(`${spot}.then((is) => is === '0.5000,bottom,0')`);
    expect(await app.page.evaluate(`[over.innerWidth, over.innerHeight].join()`)).toBe('300,80');
    expect(await app.page.evaluate(`over.open('about:blank') === null`)).toBe(true);
    await app.page.evaluate(`over.close()`);
    await app.page.until(`${spot}.then((is) => is === '')`);
  });

  test('the page has four functions of the app, which does only what is on its list', async () => {
    expect(await app.page.evaluate(`Object.keys(carrierDesktop).sort().join()`)).toBe('ask,installed,mac,onPick,pathOf,send');
    expect(await app.page.evaluate(`carrierDesktop.ask('openAtLogin').then((on) => typeof on)`)).toBe('boolean');
    expect(await app.page.evaluate(`carrierDesktop.ask('constructor').then(() => 'answered', () => 'refused')`)).toBe('refused');
  });

  test.runIf(process.platform === 'darwin')('the machine is held awake while the page asks for it, and let go when the page is gone', async () => {
    const isHeld = () => execFileSync('pmset', ['-g', 'assertions'], { encoding: 'utf8' }).includes(`pid ${app.pid}(`);
    expect(isHeld()).toBe(false);
    await app.page.evaluate(`carrierDesktop.send({ do: 'hold', system: 'yes', screen: false })`);
    await app.page.evaluate(`carrierDesktop.ask('openAtLogin')`); // answered after the one before
    expect(isHeld()).toBe(false);
    await app.page.evaluate(`carrierDesktop.send({ do: 'hold', system: true, screen: false })`);
    await desktop.until(isHeld, 'held awake');
    await app.page.evaluate('location.reload()');
    await desktop.until(() => isHeld() === false, 'let go');
    await app.page.until(connected);
  });

  test('files dropped on a message and pasted in it are attached, a folder by its path, and one dropped anywhere else does not take the page away', async () => {
    writeFileSync(join(desktop.home, 'dropped file.txt'), 'hello');
    mkdirSync(join(desktop.home, 'dropped folder'));
    const drop = async (x: number, y: number) => {
      const data = { items: [], files: [join(desktop.home, 'dropped file.txt'), join(desktop.home, 'dropped folder')], dragOperationsMask: 1 };
      for (const type of ['dragEnter', 'dragOver', 'drop']) await app.page.send('Input.dispatchDragEvent', { type, x, y, data });
    };
    const before = await app.page.evaluate('location.href');
    await drop(1, 1);
    expect(await app.page.evaluate('location.href')).toBe(before);
    expect(await app.page.evaluate(`document.body.innerText.includes('dropped file.txt')`)).toBe(false);

    const [x, y] = JSON.parse((await app.page.evaluate(`(() => {
      const box = document.querySelector('textarea');
      box.scrollIntoView({ block: 'center' });
      const { left, top } = box.getBoundingClientRect();
      return JSON.stringify([left + 5, top + 5]);
    })()`)) as string) as [number, number];
    await drop(x, y);
    await app.page.until(`['dropped file.txt', 'dropped folder'].every((name) => document.querySelector('[data-name="' + name + '"][data-state=done]') !== null)`);

    await app.page.evaluate(`(() => {
      const data = new DataTransfer();
      data.items.add(new File(['x'], 'image.png', { type: 'image/png' }));
      document.querySelector('textarea').dispatchEvent(new ClipboardEvent('paste', { clipboardData: data, bubbles: true, cancelable: true }));
    })()`);
    await app.page.until(`[...document.querySelectorAll('[data-state=done]')].some(({ dataset }) => /^Image \\d{4}-\\d\\d-\\d\\d at [\\d.]+png$/.test(dataset.name))`);
  });

  test('a second one leaves the first alone and ends', async () => {
    await desktop.launch().ended;
    expect(desktop.isRunning(app.pid)).toBe(true);
  });

  test('when its Carrier dies another takes its place, and the page goes on without loading again', async () => {
    await app.page.evaluate('void (window.same = true)');
    const first = desktop.carrierOf(app.pid);
    process.kill(first, 'SIGKILL');
    const second = await desktop.until(() => [desktop.carrierOf(app.pid)].find((pid) => pid > 0 && pid !== first), 'another Carrier');
    expect(second).not.toBe(first);
    await app.page.until(`fetch('/').then(() => ${connected})`);
    expect(await app.page.evaluate('window.same')).toBe(true);
  });

  test('a page that dies loads again', async () => {
    void app.page.send('Page.crash');
    await new Promise((resolve) => setTimeout(resolve, 2000)); // asked while it dies, the debugging connection never answers again
    await app.page.until(`window.same === undefined && ${connected}`);
  });

  test('a page that dies along with its Carrier loads once there is another', async () => {
    await app.page.evaluate('void (window.same = true)');
    process.kill(desktop.carrierOf(app.pid), 'SIGKILL');
    void app.page.send('Page.crash');
    await new Promise((resolve) => setTimeout(resolve, 2000));
    await app.page.until(`window.same === undefined && ${connected}`);
  });

  test('leaving ends its Carrier, and what the page keeps is there the next time', async () => {
    await app.page.evaluate(`localStorage.setItem('kept', 'yes')`);
    await app.page.evaluate(press('Choose a workspace'));
    await app.page.until(`document.querySelector('[role=dialog]')?.innerText.includes('Scratch')`);
    await app.page.evaluate(press('Scratch'));
    await app.page.evaluate(`(() => {
      const box = document.querySelector('textarea');
      Object.getOwnPropertyDescriptor(HTMLTextAreaElement.prototype, 'value').set.call(box, 'written just before leaving');
      box.dispatchEvent(new Event('input', { bubbles: true }));
    })()`);
    const carrier = desktop.carrierOf(app.pid);
    await app.page.evaluate(`void setTimeout(() => { for (const end = Date.now() + 2000; Date.now() < end;); })`); // a page that is busy, as on a slow machine
    app.kill('SIGTERM');
    await app.ended;
    expect(desktop.isRunning(carrier)).toBe(false);
    app = await desktop.open();
    await app.page.until(connected);
    expect(await app.page.evaluate(`localStorage.getItem('kept')`)).toBe('yes');
    await app.page.until(`document.body.innerText.includes('written just before leaving')`);
  });

  test('one that is killed leaves no Carrier behind', async () => {
    const carrier = desktop.carrierOf(app.pid);
    expect(carrier).toBeGreaterThan(0);
    app.kill('SIGKILL');
    await app.ended;
    await desktop.until(() => desktop.isRunning(carrier) === false, 'its Carrier ends');
  });
});
