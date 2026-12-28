import { expect, test } from 'vitest';
import { preferencesStore, type Preferences } from '../../../../src/client/preferences/preferences.ts';
import type { FeedRow } from './feed/rows.ts';
import { callStartsOpen, footerParts, hasMessageBox, returnSends, runStartsOpen, shownRows } from './look.ts';

const chosen = (over: Partial<Preferences> = {}): Preferences => ({ ...preferencesStore({ getItem: () => null, setItem: () => {} }).state(), ...over });

test('Return sends or makes a new line as the person chose, and with ⇧ it never sends', () => {
  const presses = [{ mod: false, shift: false }, { mod: true, shift: false }, { mod: false, shift: true }, { mod: true, shift: true }];
  expect(presses.map((press) => returnSends('return', press))).toEqual([true, false, false, false]);
  expect(presses.map((press) => returnSends('commandReturn', press))).toEqual([false, true, false, false]);
});

test('the tools and the reasoning show only if they are wanted, and a run left with nothing goes', () => {
  const run = (id: string, over: object) => ({ id, row: 'tools', calls: [], thoughts: [], subagents: [], erred: false, ...over }) as unknown as FeedRow;
  const rows = [run('both', { calls: [{}], thoughts: [{}] }), run('calls', { calls: [{}] }), run('agent', { calls: [{}], subagents: [{}] }), { id: 'said', row: 'agent', text: '', writing: false } as FeedRow];
  const ids = (over: Partial<Preferences>) => shownRows(rows, chosen(over)).map(({ id }) => id);
  expect(ids({})).toEqual(['both', 'calls', 'agent', 'said']);
  expect(ids({ 'chat.toolOutput': 'hidden' })).toEqual(['both', 'agent', 'said']);
  expect(ids({ 'chat.toolOutput': 'hidden', 'chat.showReasoning': false })).toEqual(['agent', 'said']);
});

test('a failed call opens by itself unless the person does not want it, and the footer shows when they chose', () => {
  const open = (over: Partial<Preferences>) => (['ok', 'failed'] as const).map((status) => callStartsOpen({ status }, chosen(over)));
  expect([open({}), open({ 'chat.opensFailedCalls': false }), open({ 'chat.toolOutput': 'expanded' }), open({ 'chat.toolOutput': 'hidden' })]).toEqual([[false, true], [false, false], [true, true], [false, false]]);
  expect(runStartsOpen({ calls: [{ status: 'failed' }] as never }, chosen())).toBe(true);
  const seen = (shows: Preferences['chat.footerShows']) => [{ pointed: false, last: false }, { pointed: false, last: true }, { pointed: true, last: false }].map((at) => footerParts(at, chosen({ 'chat.footerShows': shows })) !== undefined);
  expect([seen('hover'), seen('last'), seen('always')]).toEqual([[false, false, true], [false, true, true], [true, true, true]]);
});

test('a past session is only read, and a call has a box only when the person wants it', () => {
  const boxes = (inCalls: boolean) => [{ archived: false }, { archived: false, call: true as const }, { archived: true, call: true as const }].map((session) => hasMessageBox(session, chosen({ 'call.messageBox': inCalls })));
  expect([boxes(false), boxes(true)]).toEqual([[true, false, false], [true, true, false]]);
});
