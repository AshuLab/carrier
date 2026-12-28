import type { EngineRequest } from '../../../../../src/client/connection/protocol.ts';
import { Disconnected, Refused } from '../../../../../src/client/connection/service.ts';
import { remember, type Memory } from '../../base/memory.ts';
import { store } from '../../../../../src/client/base/store.ts';
import type { HostConnection } from '../../../../../src/client/host/host.ts';
import { attachments, uploading, type AttachedFile } from '../../../../../src/client/message/attachments.ts';
import type { Fleet } from '../fleet.ts';
import { epicName } from './actions.ts';
import type { EpicDetail } from './history.ts';
import type { ActiveEpic, EpicKey, Snapshot } from './rows.ts';

type Sent = NonNullable<Extract<EngineRequest, { cmd: 'resumeEpic' }>['answer']>;
export type Side = NonNullable<Sent['side']>;
export type Answer = NonNullable<EpicDetail['answers']>[number];
/** `unconfirmed`: the connection was lost, and another one waits until Fleet says whether this one arrived. */
type Phase = { is: 'idle' } | { is: 'sending' | 'unconfirmed'; since: number };
type Draft = { text: string; option?: string; side?: Side; files: AttachedFile[] };
export type AnswerState = Draft & { isSmall: boolean; phase: Phase; /** Why the last one did not go. */ problem?: Error | 'notTaken' };
/** What an answer is to: of a disagreement, one side has to be taken. */
export type Asked = { stage: Answer['stage']; round: number | null; isDisagreement: boolean; /** When the last agent started: the answer is not older. */ askedAt: number };

const KEY = 'carrier.epicAnswers';
/** The most Fleet takes. */
const MOST_TEXT = 8000;
const MOST_FILES = 10;
/** Longer than Fleet takes to restart an epic: after it, one that was lost and did not show up was not taken. */
const CONFIRM_MS = 60_000;
/** Fleet has the answer, and restarts the epic on it later. */
const savedCodes = new Set<string | undefined>(['resume.savedWhileStopping', 'resume.savedNotRestarted']);

/** Tells one stop of an epic from the next, so that a new one begins with an empty box. */
export const stopOf = ({ finishedAt, stageSince }: ActiveEpic) => String(finishedAt ?? stageSince);

/** Why it cannot be sent as it is. */
export function blockedBy({ text, files }: Draft): { why: 'tooLong'; over: number } | { why: 'tooManyFiles' | 'badFile' } | undefined {
  const over = text.trim().length - MOST_TEXT;
  if (over > 0) return { why: 'tooLong', over };
  if (files.length > MOST_FILES) return { why: 'tooManyFiles' };
  return files.some(({ problem }) => problem !== undefined) ? { why: 'badFile' } : undefined;
}
export const hasDraft = ({ text, files }: Draft) => text.trim() !== '' || files.length > 0;
export const canSend = (state: AnswerState) =>
  state.phase.is === 'idle' && blockedBy(state) === undefined && state.files.some(uploading) === false && (state.option !== undefined || state.side !== undefined || hasDraft(state));

type Kept = Draft & { stop: string; sentAt?: number };
function readKept(memory: Memory): Record<string, Kept> {
  try {
    return (JSON.parse(memory.getItem(KEY) ?? '{}') as Record<string, Kept> | null) ?? {};
  } catch {
    return {};
  }
}

/** The answers the person writes to the epics that wait for them: the draft of each stop, kept between visits, and what was sent and Fleet does not list yet. */
export function epicAnswers({ fleet, host, memory }: { fleet: Fleet; host: HostConnection; memory: Memory }) {
  const { state, set, subscribe } = store<{ sent: Record<string, { stop: string; answer: Answer; /** Why the epic did not restart on it yet. */ note?: string }[]> }>({ sent: {} });
  const boxes = new Map<string, ReturnType<typeof makeBox>>();
  const keep = (name: string, draft: Kept | undefined) => {
    const { [name]: _, ...others } = readKept(memory);
    remember(memory, KEY, JSON.stringify(draft === undefined ? others : { ...others, [name]: draft }));
  };

  const makeBox = (epic: EpicKey, stop: string) => {
    const name = epicName(epic);
    const saved = readKept(memory)[name];
    const mine = saved?.stop === stop ? saved : undefined;
    const box = store<AnswerState>({ text: mine?.text ?? '', option: mine?.option, side: mine?.side, files: mine?.files ?? [], isSmall: false, phase: mine?.sentAt === undefined ? { is: 'idle' } : { is: 'unconfirmed', since: mine.sentAt } });
    const change = (next: Partial<AnswerState>) => {
      box.set(next);
      if (boxes.get(name) !== made) return;
      const { text, option, side, files, phase } = box.state();
      const isEmpty = text === '' && option === undefined && side === undefined && files.length === 0 && phase.is === 'idle';
      // a file that is still going up cannot be read again once the page is gone
      keep(name, isEmpty ? undefined : { stop, text, option, side, files: files.filter(({ copy }) => copy !== undefined), ...(phase.is !== 'idle' && { sentAt: phase.since }) });
    };
    const files = attachments(host, () => box.state().files, (next) => change({ files: next }));
    const took = (answer: Answer, note?: string) => {
      set({ sent: { ...state().sent, [name]: [...(state().sent[name] ?? []), { stop, answer, note }] } });
      boxes.delete(name);
      keep(name, undefined);
      for (const { id } of box.state().files) files.remove(id); // Fleet has its own copies by now
    };
    const made = {
      state: box.state,
      subscribe: box.subscribe,
      files,
      stop,
      epic,
      took,
      setText: (text: string) => change({ text }),
      /** Puts this in the box in the place of its words and its files; the option that was chosen stays. */
      replace: ({ text }: { text: string }) => {
        for (const { id } of box.state().files) files.remove(id);
        change({ text });
      },
      /** The same one again takes it back. */
      chooseOption: (option: string) => change({ option: box.state().option === option ? undefined : option }),
      chooseSide: (side: Side) => change({ side: box.state().side === side ? undefined : side }),
      setSmall: (isSmall: boolean) => change({ isSmall }),
      notTaken: () => change({ phase: { is: 'idle' }, problem: 'notTaken' }),
      send: async ({ stage, round, isDisagreement, askedAt }: Asked) => {
        if (canSend(box.state()) === false) return;
        const { text, option, side, files: attached } = box.state();
        const since = Date.now();
        const paths = attached.flatMap(({ copy }) => copy?.path ?? []);
        // words with no side are a decision for both, which only a side makes Fleet keep
        const answer: Sent = { text: text.trim() || undefined, option, files: paths.length > 0 ? paths : undefined, side: side ?? (isDisagreement ? 'more' : undefined) };
        const took = (note?: string) => made.took({ at: Math.max(since, askedAt), stage, round, slot: null, text: answer.text ?? null, option: option ?? null, files: attached.map(({ name: file }) => file), side: answer.side ?? null }, note);
        if (fleet.state().status !== 'connected') return change({ problem: new Disconnected('not connected') });
        change({ phase: { is: 'sending', since }, problem: undefined });
        try {
          await fleet.ask('resumeEpic', { repo: epic.repo, issue: epic.issue, answer });
          took();
          fleet.readAll();
        } catch (error) {
          if (error instanceof Refused && savedCodes.has(error.code)) took(error.message);
          else if (error instanceof Disconnected) change({ phase: { is: 'unconfirmed', since } });
          else change({ phase: { is: 'idle' }, problem: error as Error });
        }
      },
    };
    return made;
  };

  const settle = async (snapshot: Snapshot) => {
    const active = new Map(snapshot.epics.map((epic) => [epicName(epic), epic]));
    for (const box of [...boxes.values()]) {
      const { phase } = box.state();
      if (phase.is !== 'unconfirmed') continue;
      const stuck = active.get(epicName(box.epic));
      const detail = await fleet.ask('epic', { repo: box.epic.repo, issue: box.epic.issue }).catch(() => undefined);
      if (detail === undefined || box.state().phase !== phase) continue;
      const listed = detail.answers?.findLast(({ at }) => at >= phase.since - 1000);
      if (listed !== undefined) box.took(listed);
      else if (snapshot.now >= phase.since + CONFIRM_MS && stuck !== undefined && stopOf(stuck) === box.stop) box.notTaken();
    }
    const elsewhere = new Set([...snapshot.queue, ...snapshot.done, ...snapshot.finished].map(epicName));
    for (const [name, { stop }] of Object.entries(readKept(memory))) {
      const epic = active.get(name);
      const isOver = elsewhere.has(name) || (epic !== undefined && (epic.status !== 'needs_human' || stopOf(epic) !== stop));
      if (isOver === false || boxes.get(name)?.state().phase.is === 'sending') continue; // one on its way ends by its own answer
      boxes.delete(name);
      keep(name, undefined);
    }
  };
  let asked: string | undefined;
  let unwatch: (() => void) | undefined;

  return {
    state,
    subscribe,
    start: () => void (unwatch ??= fleet.snapshot.subscribe(() => {
      const { value } = fleet.snapshot.state();
      if (value !== undefined) void settle(value);
    })),
    stop: () => {
      unwatch?.();
      unwatch = undefined;
    },
    /** The box of one stop; a draft of another stop is not shown. */
    box: (epic: EpicKey, stop: string) => {
      const known = boxes.get(epicName(epic));
      if (known?.stop === stop) return known;
      const box = makeBox({ repo: epic.repo, issue: epic.issue }, stop);
      boxes.set(epicName(epic), box);
      return box;
    },
    /** The answer to this stop, once Fleet has it: the box goes although the epic is still stopped. */
    answered: (epic: EpicKey, stop: string) => state().sent[epicName(epic)]?.findLast((one) => one.stop === stop),
    /** What Fleet lists, with the ones sent from here that it does not yet. */
    listed: (epic: EpicKey, detail: EpicDetail | undefined): Answer[] => {
      const listed = detail?.answers ?? [];
      const isListed = (mine: Answer) => listed.some(({ at, stage, text, option, side }) => at >= mine.at - 1000 && stage === mine.stage && text === mine.text && option === mine.option && side === mine.side);
      return [...listed, ...(state().sent[epicName(epic)] ?? []).map(({ answer }) => answer).filter((mine) => isListed(mine) === false)];
    },
    /** Its box takes the keyboard once, when it is on screen: it was asked for from another page. */
    askFocus: (epic: EpicKey) => void (asked = epicName(epic)),
    takeFocus: (epic: EpicKey) => {
      if (asked !== epicName(epic)) return false;
      asked = undefined;
      return true;
    },
  };
}
export type EpicAnswers = ReturnType<typeof epicAnswers>;
export type AnswerBox = ReturnType<EpicAnswers['box']>;
