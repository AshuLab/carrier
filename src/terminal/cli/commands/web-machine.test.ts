import { beforeEach, expect, test, vi } from 'vitest';
import { webMachine } from './web-machine.ts';

const control = vi.hoisted(() => ({ serverInstall: vi.fn(async () => 0), serverUninstall: vi.fn(async () => 0), serverStart: vi.fn(async () => 0), serverStop: vi.fn(async () => 0) }));
const report = vi.hoisted(() => ({ serverReport: vi.fn() }));
vi.mock('./server-control.ts', () => control);
vi.mock('./server-report.ts', () => report);

const standing = (over: object) => ({ listen: null, startup: { installed: false }, tailscale: { installed: false }, ...over });
const keep = async (on: boolean) => {
  const reply = await webMachine('/tmp/none').answer(JSON.stringify({ cmd: 'keepSharing', on }));
  expect(reply).toMatchObject({ ok: true });
};
beforeEach(() => vi.clearAllMocks());

test('keeping the server listens on Tailscale when there is one, and no longer keeping it leaves it as it ran', async () => {
  report.serverReport.mockResolvedValue(standing({ tailscale: { installed: true, state: 'Running', ips: ['100.64.0.1'], dnsName: null } }));
  await keep(true);
  report.serverReport.mockResolvedValue(standing({}));
  await keep(true);
  expect(control.serverInstall.mock.calls).toEqual([['/tmp/none', { listen: 'tailscale:47770' }], ['/tmp/none', { listen: '127.0.0.1:47770' }]]);
  await keep(false);
  expect(control.serverStart).not.toHaveBeenCalled();
  report.serverReport.mockResolvedValue(standing({ listen: { host: '100.64.0.1', port: 47770 } }));
  await keep(false);
  expect(control.serverUninstall).toHaveBeenCalledTimes(2);
  expect(control.serverStart.mock.calls).toEqual([['/tmp/none', { listen: '100.64.0.1:47770' }]]);
});
