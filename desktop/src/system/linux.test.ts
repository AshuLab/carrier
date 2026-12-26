import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { expect, onTestFinished, test, vi } from 'vitest';
import { autostart } from './login.ts';
import { hasTray } from './tray-host.ts';

test('opening at login writes a file the system reads, and takes it away', () => {
  const folder = mkdtempSync(join(tmpdir(), 'carrier-login-'));
  onTestFinished(() => rmSync(folder, { recursive: true, force: true }));
  const login = autostart('/opt/My "Carrier" 100%/carrier', folder);
  expect(login.read()).toBe(false);
  login.set(true);
  expect(login.read()).toBe(true);
  expect(readFileSync(join(folder, 'autostart', 'carrier.desktop'), 'utf8')).toContain('Exec="/opt/My \\"Carrier\\" 100%%/carrier"\n');
  login.set(false);
  login.set(false);
  expect(login.read()).toBe(false);
});

test('a desktop that does not say it has a tray has none', async () => {
  const says = (stdout: string) => vi.fn().mockResolvedValue({ stdout }) as never;
  expect(await hasTray('linux', says('(true,)\n'))).toBe(true);
  expect(await hasTray('linux', says('(false,)\n'))).toBe(false);
  expect(await hasTray('linux', vi.fn().mockRejectedValue(new Error('no gdbus')) as never)).toBe(false);
  expect(await hasTray('darwin', says('(false,)\n'))).toBe(true);
});
