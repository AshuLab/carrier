import { expect, test } from 'vitest';
import { roleSlots, roleFlagSuffixes } from '../wizard/roles.ts';
import { extraReviewerOptionsOf, parseCli, usage } from './args.ts';

test('no command means run, and --config and --help are flags of any command', () => {
  expect(parseCli(['--config', 'x.json'])).toMatchObject({ ok: true, command: undefined, flags: { config: 'x.json' } });
  expect(parseCli(['doctor', '--config', 'x.json'])).toMatchObject({ ok: true, command: 'doctor' });
  expect(parseCli(['-h'])).toMatchObject({ ok: true, flags: { help: true } });
  expect(parseCli([])).toMatchObject({ ok: true, command: undefined, flags: {} });
});

test.each(['AshuLab/carrier#0', 'AshuLab/carrier#1.5', 'AshuLab/carrier#01x', 'carrier#1', 'a/b/c#1', '../b#1', 'a/..#1', ' AshuLab/carrier#1', 'AshuLab/carrier #1', '#1', ])(
  'restart with the argument "%s" is a usage error',
  (target) => {
    const parsed = parseCli(['restart', target]);
    expect(parsed.ok).toBe(false);
    expect(parsed.ok === false && parsed.message).toContain('owner/name#N');
  },
);

test('restart without its argument or with a second one is a usage error, and the argument belongs to no other command', () => {
  expect(parseCli(['restart'])).toMatchObject({ ok: false, message: expect.stringContaining('owner/name#N') });
  expect(parseCli(['restart', 'A/a#1', 'B/b#2'])).toMatchObject({ ok: false });
  expect(parseCli(['status', 'A/a#1'])).toEqual({ ok: false, message: 'Unknown command: status A/a#1' });
});

test('restart takes --extra-reviewer-option "<key>=<option>", repeated, and refuses one that is not a key and an option or names a key twice', () => {
  expect(parseCli(['restart', 'A/a#1', '--extra-reviewer-option', 'seguridad-api=codex', '--extra-reviewer-option=usabilidad=claude'])).toMatchObject({ ok: true, flags: { 'extra-reviewer-option': ['seguridad-api=codex', 'usabilidad=claude'] } });
  for (const value of ['codex', 'seguridad-api=', '=codex', 'Seguridad=codex', '2a=codex']) expect(parseCli(['restart', 'A/a#1', '--extra-reviewer-option', value])).toMatchObject({ ok: false, message: expect.stringContaining('--extra-reviewer-option takes "<key>=<option>"') });
  expect(parseCli(['restart', 'A/a#1', '--extra-reviewer-option', 'usabilidad=a', '--extra-reviewer-option', 'usabilidad=b'])).toMatchObject({ ok: false, message: expect.stringContaining('usabilidad twice') });
  expect(extraReviewerOptionsOf(['seguridad-api=codex'])).toEqual({ ok: true, options: { 'seguridad-api': 'codex' } });
  expect(usage()).toContain('--extra-reviewer-option "<key>=<option>"');
});

test('restart takes --from ship, review or fix and refuses any other', () => {
  for (const from of ['ship', 'review', 'fix']) expect(parseCli(['restart', 'A/a#1', '--from', from])).toMatchObject({ ok: true, flags: { from } });
  expect(parseCli(['restart', 'A/a#1'])).toMatchObject({ ok: true });
  for (const from of ['merged', '', 'Review', 'lead']) expect(parseCli(['restart', 'A/a#1', '--from', from])).toEqual({ ok: false, message: '--from takes ship, review, fix' });
  expect(usage()).toContain('--from <ship|review|fix>');
});

test('restart takes --extra-rounds as a positive whole number and refuses zero, a negative, a fraction and text, naming the flag', () => {
  expect(parseCli(['restart', 'A/a#1', '--from', 'review', '--extra-rounds', '3'])).toMatchObject({ ok: true, flags: { 'extra-rounds': '3' } });
  for (const rounds of ['0', '-1', '1.5', 'two', '', '007']) expect(parseCli(['restart', 'A/a#1', `--extra-rounds=${rounds}`])).toEqual({ ok: false, message: '--extra-rounds takes a positive whole number' });
  expect(parseCli(['restart', 'A/a#1', '--extra-rounds', '-1'])).toMatchObject({ ok: false, message: expect.stringContaining('--extra-rounds') });
  expect(usage()).toContain('--extra-rounds <K>');
});

test('recover takes one owner/name#N and nothing else', () => {
  expect(parseCli(['recover', 'AshuLab/carrier#12'])).toMatchObject({ ok: true, command: 'recover', target: { repo: 'AshuLab/carrier', issue: 12 } });
  expect(parseCli(['recover'])).toMatchObject({ ok: false, message: expect.stringContaining('recover takes one epic as owner/name#N') });
  expect(parseCli(['recover', 'AshuLab/carrier'])).toMatchObject({ ok: false });
  expect(usage()).toContain('carrier recover <owner/name>#<issue>');
});

test('every role the table asks takes its flags, and a slot added to the table adds them with no other option code', () => {
  for (const slot of roleSlots) {
    for (const suffix of roleFlagSuffixes) expect(parseCli(['init', `--${slot}${suffix}`, 'x'])).toMatchObject({ ok: true, command: 'init', flags: { [`${slot}${suffix}`]: 'x' } });
    expect(parseCli(['init', `--${slot}-failover`, 'codex'])).toMatchObject({ ok: true, flags: { [`${slot}-failover`]: ['codex'] } });
  }
  expect(roleSlots).toEqual(['author', 'reviewer', 'lead-reviewer']);
  // no flag of init or restart names an extra reviewer by its place
  for (const flag of ['--reviewer-2', '--reviewer-3-effort', '--reviewer-4-failover']) {
    expect(parseCli(['init', flag, 'x'])).toMatchObject({ ok: false, message: expect.stringContaining(flag) });
    expect(parseCli(['restart', 'A/a#1', flag, 'x'])).toMatchObject({ ok: false, message: expect.stringContaining(flag) });
  }
  expect(usage()).not.toMatch(/reviewer-[234]/);
  expect(usage()).toContain('--extra-reviewer "<name>=<harness>:<model>"');
  expect(parseCli(['init', '--orchestrator-profile', 'gh'])).toMatchObject({ ok: true, flags: { 'orchestrator-profile': 'gh' } });
  expect(parseCli(['init', '--lead-reviewer-effort', 'high', '--lead-reviewer-persona-prompt', 'p'])).toMatchObject({ ok: true, flags: { 'lead-reviewer-effort': 'high', 'lead-reviewer-persona-prompt': 'p' } });
});

test('carrier server takes its actions, and block and allow with one device, and nothing else', () => {
  for (const action of ['start', 'stop', 'status', 'install', 'uninstall', 'logs', 'new-token']) expect(parseCli(['server', action])).toMatchObject({ ok: true, command: 'server', action });
  expect(parseCli(['server', 'start', '--listen', '100.64.0.1:47770'])).toMatchObject({ ok: true, action: 'start', flags: { listen: '100.64.0.1:47770' } });
  expect(parseCli(['server', '--listen', '127.0.0.1:1'])).toMatchObject({ ok: true, command: 'server' });
  expect(parseCli(['server', 'install', '--listen', 'tailscale'])).toMatchObject({ ok: true, action: 'install', flags: { listen: 'tailscale' } });
  expect(parseCli(['server', 'logs', '-n', '20', '-f'])).toMatchObject({ ok: true, action: 'logs', flags: { lines: '20', follow: true } });
  expect(parseCli(['server'])).not.toHaveProperty('action');
  for (const action of ['block', 'allow']) {
    expect(parseCli(['server', action, 'my phone'])).toMatchObject({ ok: true, action, device: 'my phone' });
    expect(parseCli(['server', action])).toMatchObject({ ok: false });
    expect(parseCli(['server', action, 'a', 'b'])).toMatchObject({ ok: false });
  }
  expect(parseCli(['server', 'restart'])).toMatchObject({ ok: false });
});

test('carrier web takes a port and no action', () => {
  expect(parseCli(['web'])).toMatchObject({ ok: true, command: 'web' });
  expect(parseCli(['web', '--port', '5000'])).toMatchObject({ ok: true, command: 'web', flags: { port: '5000' } });
  expect(parseCli(['web', '--attached', '--port', '5000'])).toMatchObject({ ok: true, flags: { attached: true, port: '5000' } });
  expect(parseCli(['web', 'start'])).toMatchObject({ ok: false });
});
