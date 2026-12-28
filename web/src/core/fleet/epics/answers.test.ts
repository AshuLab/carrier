import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { Disconnected, Refused } from '../../../../../src/client/connection/service.ts';
import { fakeMemory, settled } from '../../../../../src/client/base/fake.ts';
import type { HostConnection } from '../../../../../src/client/host/host.ts';
import type { AttachedFile } from '../../../../../src/client/message/attachments.ts';
import type { Fleet } from '../fleet.ts';
import { blockedBy, canSend, epicAnswers, type AnswerState, type Asked } from './answers.ts';
import type { EpicDetail } from './history.ts';
import type { ActiveEpic, Snapshot } from './rows.ts';

// The cases of `apple/Tests/CarrierCoreTests/Epics/EpicAnswerTests.swift`.

beforeEach(() => void vi.useFakeTimers({ now: 10_000 }));
afterEach(() => void vi.useRealTimers());

const epic = { repo: 'acme/web', issue: 12 };
const asked: Asked = { stage: 'ship', round: null, isDisagreement: false, askedAt: 0 };
const stopped = { ...epic, status: 'needs_human', finishedAt: 500, stageSince: 100 } as ActiveEpic;
const uploaded = (path: string) => ({ id: path, name: path.split('/').at(-1)!, kind: 'other', size: 3, copy: { id: 'c1', path } }) as unknown as AttachedFile;

function world() {
  const memory = fakeMemory();
  let say = () => {};
  let snapshot: Snapshot | undefined;
  let detail: Partial<EpicDetail> = {};
  const resume = vi.fn(async (_: object) => {});
  const fleet = {
    state: () => ({ status: 'connected' }), readAll: () => {},
    ask: async (cmd: string, args: object) => (cmd === 'epic' ? detail : resume(args)),
    snapshot: { state: () => ({ value: snapshot }), subscribe: (tell: () => void) => ((say = tell), () => {}) },
  } as unknown as Fleet;
  const make = () => epicAnswers({ fleet, host: {} as HostConnection, memory });
  const hear = async (now: number, epics: ActiveEpic[], known: Partial<EpicDetail> = {}) => {
    snapshot = { now, epics, queue: [], done: [], finished: [] } as unknown as Snapshot;
    detail = known;
    say();
    await settled();
  };
  return { make, resume, hear };
}
const draft = (more: Partial<AnswerState>): AnswerState => ({ text: '', files: [], isSmall: false, phase: { is: 'idle' }, ...more });

test('a draft stays between visits, and a new stop starts empty', () => {
  const { make } = world();
  const box = make().box(epic, '500');
  box.setText('Keep it');
  box.chooseOption('A');
  expect(make().box(epic, '500').state()).toMatchObject({ text: 'Keep it', option: 'A' });
  expect(make().box(epic, '900').state().text).toBe('');
  box.chooseOption('A'); // again takes it back
  expect(box.state().option).toBeUndefined();
});

test('an option, a side, words or files alone can be sent, and the limits are said before', () => {
  expect(canSend(draft({}))).toBe(false);
  for (const one of [{ option: 'A' }, { side: 'more' as const }, { text: ' words \n' }, { files: [uploaded('/h/a.png')] }, { text: 'x'.repeat(8000) }]) expect(canSend(draft(one))).toBe(true);
  expect(blockedBy(draft({ text: 'x'.repeat(8001) }))).toEqual({ why: 'tooLong', over: 1 });
  expect(blockedBy(draft({ files: Array.from({ length: 11 }, (_, at) => uploaded(`/h/${at}.png`)) }))).toEqual({ why: 'tooManyFiles' });
  const bad = draft({ files: [{ ...uploaded('/h/a.png'), problem: 'missing' } as unknown as AttachedFile] });
  expect([blockedBy(bad), canSend(bad)]).toEqual([{ why: 'badFile' }, false]);
});

test('a taken answer shows at once, and once when Fleet lists it', async () => {
  const { make, resume } = world();
  const answers = make();
  const box = answers.box(epic, '500');
  box.setText(' Keep it ');
  void box.send(asked);
  await box.send(asked); // one at a time
  await settled();
  expect(resume.mock.calls).toEqual([[{ ...epic, answer: { text: 'Keep it' } }]]);
  expect([answers.answered(epic, '500') !== undefined, answers.answered(epic, '900')]).toEqual([true, undefined]);
  expect(answers.listed(epic, undefined)).toMatchObject([{ text: 'Keep it', stage: 'ship' }]);
  const known = [{ ...answers.listed(epic, undefined)[0]!, at: 10_200 }];
  expect(answers.listed(epic, { answers: known } as EpicDetail)).toEqual(known);
  expect(make().box(epic, '500').state().text).toBe('');
});

test('a refusal keeps the draft and says why; one that Fleet saved is not asked again', async () => {
  const { make, resume } = world();
  const answers = make();
  const box = answers.box(epic, '500');
  box.setText('Keep it');
  resume.mockRejectedValueOnce(new Refused('answer file too large', 'resume.answerFileTooLarge'));
  await box.send(asked);
  expect(box.state()).toMatchObject({ text: 'Keep it', phase: { is: 'idle' }, problem: { code: 'resume.answerFileTooLarge' } });
  resume.mockRejectedValueOnce(new Refused('Saved.', 'resume.savedNotRestarted'));
  await box.send(asked);
  expect(answers.answered(epic, '500')!.note).toMatch(/^Saved\./);
});

test('a lost reply waits for Fleet before another one can be sent', async () => {
  const { make, resume, hear } = world();
  const answers = make();
  answers.start();
  const box = answers.box(epic, '500');
  box.setText('Keep it');
  resume.mockRejectedValueOnce(new Disconnected('lost'));
  await box.send(asked);
  expect([canSend(box.state()), canSend(make().box(epic, '500').state())]).toEqual([false, false]);
  await hear(20_000, [stopped]);
  expect(canSend(box.state())).toBe(false);
  await hear(70_000, [stopped]);
  expect(box.state()).toMatchObject({ phase: { is: 'idle' }, problem: 'notTaken', text: 'Keep it' });
});

test('a lost reply that Fleet lists drops the draft', async () => {
  const { make, resume, hear } = world();
  const answers = make();
  answers.start();
  const box = answers.box(epic, '500');
  box.setText('Keep it');
  resume.mockRejectedValueOnce(new Disconnected('lost'));
  await box.send(asked);
  await hear(20_000, [stopped], { answers: [{ at: 10_100, stage: 'ship', round: null, slot: null, text: 'Keep it', option: null, files: [], side: null }] });
  expect(answers.answered(epic, '500')).toBeDefined();
  expect(make().box(epic, '500').state().text).toBe('');
});

test('a stop that is over drops its draft', async () => {
  const { make, hear } = world();
  const answers = make();
  answers.start();
  answers.box(epic, '500').setText('Old');
  await hear(20_000, [stopped]);
  expect(make().box(epic, '500').state().text).toBe('Old');
  await hear(20_000, [{ ...stopped, status: 'running' }]);
  expect(make().box(epic, '500').state().text).toBe('');
});

test('words with no side taken are a decision for both', async () => {
  const { make, resume } = world();
  const answers = make();
  const box = answers.box(epic, '500');
  box.setText('Keep the column');
  await box.send({ ...asked, isDisagreement: true, askedAt: 12_000 });
  expect(resume).toHaveBeenCalledWith({ ...epic, answer: { text: 'Keep the column', side: 'more' } });
  expect(answers.listed(epic, undefined)).toMatchObject([{ at: 12_000, side: 'more' }]); // not older than who asked
});

test('the box takes the keyboard once, and only for its own epic', () => {
  const answers = world().make();
  answers.askFocus(epic);
  expect([answers.takeFocus({ ...epic, issue: 13 }), answers.takeFocus(epic), answers.takeFocus(epic)]).toEqual([false, true, false]);
});
