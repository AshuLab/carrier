import { afterEach, expect, test, vi } from 'vitest';
import { jobPath, jobRunsThis, serverStart } from './server-control.ts';

const launchd = vi.hoisted(() => ({
  agentState: vi.fn(),
  agentJob: vi.fn(),
  agentListen: vi.fn(),
  installAgent: vi.fn(),
}));
vi.mock('../../../connection/access/launchd.ts', async (original) => ({ ...(await original<object>()), ...launchd }));
const listening = vi.hoisted(() => ({ runningServer: vi.fn() }));
vi.mock('../../../connection/access/state.ts', async (original) => ({ ...(await original<object>()), ...listening }));

const argv = process.argv;
const home = process.env.CARRIER_HOME;
afterEach(() => {
  process.argv = argv;
  if (home === undefined) delete process.env.CARRIER_HOME;
  else process.env.CARRIER_HOME = home;
  vi.clearAllMocks();
});

test("a compiled Carrier's login job keeps the folder of the person's node, so agents installed with npm start", () => {
  expect(jobPath('/opt/carrier-server/bin/carrier', '/Users/a/.nvm/versions/node/v26.0.0/bin/node')).toBe(
    '/opt/carrier-server/bin:/Users/a/.nvm/versions/node/v26.0.0/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin',
  );
});

test('under Node the folder of that node appears once, and with no node only Carrier and the usual folders remain', () => {
  expect(jobPath('/Users/a/.nvm/bin/node', '/Users/a/.nvm/bin/node')).toBe('/Users/a/.nvm/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin');
  expect(jobPath('/opt/carrier-server/bin/carrier', undefined)).toBe('/opt/carrier-server/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin');
});

test('a job runs this carrier only when its program is this one running server; one an older app wrote, node and its main.js, does not', () => {
  process.argv = ['bun', '/$bunfs/root/main.ts', 'server', 'status'];
  expect(jobRunsThis([process.execPath, 'server', '--listen', 'tailscale'])).toBe(true);
  expect(jobRunsThis(['/Users/a/.nvm/bin/node', '/Applications/Carrier.app/Contents/Resources/engine/dist/terminal/cli/main.js', 'server', '--listen', 'tailscale'])).toBe(false);
  expect(jobRunsThis([process.execPath])).toBe(false);
});

test('start with the login job installed writes the job again for this carrier, where it listened and with the Carrier folder it had', async () => {
  process.argv = ['bun', '/$bunfs/root/main.ts', 'server', 'start'];
  delete process.env.CARRIER_HOME;
  launchd.agentState.mockResolvedValue({ installed: true, loaded: true });
  launchd.agentListen.mockReturnValue('tailscale:47770');
  launchd.agentJob.mockReturnValue({ program: ['/old/node', '/old/main.js', 'server', '--listen', 'tailscale:47770'], environment: { PATH: '/old', CARRIER_HOME: '/Users/a/elsewhere' } });
  listening.runningServer.mockReturnValueOnce(undefined).mockReturnValue({ host: '100.64.0.1', port: 47770, pid: 42 });
  vi.spyOn(process.stdout, 'write').mockReturnValue(true);
  expect(await serverStart('/Users/a/elsewhere', {})).toBe(0);
  expect(launchd.installAgent).toHaveBeenCalledOnce();
  const [spec] = launchd.installAgent.mock.calls[0]!;
  expect(spec.program).toEqual([process.execPath, 'server', '--listen', 'tailscale:47770']);
  expect(spec.environment.CARRIER_HOME).toBe('/Users/a/elsewhere');
});
