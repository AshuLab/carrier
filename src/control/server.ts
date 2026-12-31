import { createScopedLogger } from '@ashulab/universal-logger';
import { z } from 'zod';
import type { AvailableRepo } from '../integrations/available-repos.ts';
import { controlSocketIn } from '../config/places.ts';
import { slugPattern } from '../config/extra-reviewer-key.ts';
import { optionNamePattern } from '../config/providers.ts';
import { sides, type Answer } from '../storage/answers.ts';
import type { TextParams } from '../orchestration/text-params.ts';
import { DismissRefused } from '../orchestration/dismiss-refused.ts';
import { RecoverRefused } from '../orchestration/recover-refused.ts';
import { ReloadRefused } from '../orchestration/reload-refused.ts';
import { ResumeRefused } from '../orchestration/resume-refused.ts';
import { maxSocketPathBytes, socketPathFits } from '../connection/local/socket-path.ts';
import { openLocalListener } from '../connection/local/listener.ts';
import { protocolVersion, refused, type EngineHello, type Reply } from '../protocol/messages.ts';
import { version } from '../protocol/version.ts';
import type { EpicReply, EventsReply, FileDiffReply, FilesReply, SessionsReply } from './replies.ts';

const log = createScopedLogger('control');

const MAX_LINE_BYTES = 64 * 1024;

const id = z.number().int().positive();
const repo = z
  .string()
  .max(200)
  .regex(/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/)
  .refine((value) => value.split('/').every((part) => part !== '.' && part !== '..'));
const issue = z.number().int().positive();
const optionName = z.string().regex(optionNamePattern);
const extraRounds = z.int().min(1);
// The option of each extra reviewer the epic has, by its key; an extra reviewer is at most three (the engine refuses a key the epic does not have).
const extraReviewerOptions = z.record(z.string().regex(slugPattern), optionName).refine((options) => Object.keys(options).length <= 3);
const resumeAnswer = z
  .strictObject({ text: z.string().min(1).max(8000).optional(), option: z.string().min(1).max(200).optional(), files: z.array(z.string().min(1).max(1024)).min(1).max(10).optional(), side: z.enum(sides).optional() })
  .refine((given) => Object.values(given).some((value) => value !== undefined));
// An allowlist: any other command, field or type is rejected before anything acts on it.
export const request = z.union([
  z.strictObject({ id, cmd: z.enum(['snapshot', 'pause', 'resume', 'checkNow', 'stop']) }),
  z.strictObject({ id, cmd: z.literal('tail'), executionId: z.uuid(), lines: z.number().int().min(1).max(500) }),
  z.strictObject({ id, cmd: z.literal('sessions'), repo, issue }),
  z.strictObject({ id, cmd: z.literal('events'), executionId: z.uuid(), after: z.number().int().min(0).optional(), limit: z.number().int().min(1).max(200) }),
  z.strictObject({ id, cmd: z.literal('epic'), repo, issue }),
  z.strictObject({ id, cmd: z.literal('files'), repo, issue, executionId: z.uuid().optional() }),
  z.strictObject({ id, cmd: z.literal('fileDiff'), repo, issue, section: z.string().min(1).max(100), path: z.string().min(1).max(500) }),
  z.strictObject({ id, cmd: z.literal('availableRepos'), page: z.int().min(1).max(100).optional() }),
  z.strictObject({ id, cmd: z.literal('reload') }),
  z.strictObject({ id, cmd: z.literal('resumeEpic'), repo, issue, author: optionName.optional(), reviewer: optionName.optional(), extraReviewers: extraReviewerOptions.optional(), lead: optionName.optional(), from: z.enum(['ship', 'review', 'fix']).optional(), extraRounds: extraRounds.optional(), answer: resumeAnswer.optional() }),
  z.strictObject({ id, cmd: z.literal('recoverEpic'), repo, issue }),
  z.strictObject({ id, cmd: z.literal('waitForQuota'), repo, issue }),
  z.strictObject({ id, cmd: z.literal('refreshEpic'), repo, issue }),
  z.strictObject({ id, cmd: z.literal('stopWhenFinished') }),
  z.strictObject({ id, cmd: z.literal('keepRunning') }),
  z.strictObject({ id, cmd: z.literal('dismissEpic'), repo, issue }),
  z.strictObject({ id, cmd: z.literal('subscribe') }),
]);
export type EngineRequest = z.infer<typeof request>;

/** The optional requests an engine can answer; each one's slice adds its name to `capabilities`. `claims` is no request: the engine leaves alone an issue another host has claimed. */
export type Capability = 'sessions' | 'events' | 'epic' | 'files' | 'fileDiff' | 'availableRepos' | 'availableReposPaged' | 'resumeEpic' | 'resumeFromStage' | 'resumeReviewerOptions' | 'resumeWithAnswer' | 'waitForQuota' | 'refreshEpic' | 'stopWhenFinished' | 'recoverEpic' | 'dismissEpic' | 'reload' | 'claims' | 'subscribe';
/** What the hello announces. */
export const capabilities: Capability[] = ['sessions', 'events', 'epic', 'files', 'fileDiff', 'availableRepos', 'availableReposPaged', 'resumeEpic', 'resumeFromStage', 'resumeReviewerOptions', 'resumeWithAnswer', 'waitForQuota', 'refreshEpic', 'stopWhenFinished', 'recoverEpic', 'dismissEpic', 'reload', 'claims', 'subscribe'];


/** What the socket does for the client: the same controls the interactive panel's keys use. */
export type Controls = {
  poll(): unknown;
  setPaused(paused: boolean): unknown;
  logs(executionId: string, count: number): string[];
  /** null for an epic the engine does not know. */
  sessions(repo: string, issue: number): SessionsReply | null;
  /** null for an execution the engine does not know. */
  events(executionId: string, after: number, limit: number): EventsReply | null;
  /** null for an epic the engine does not know. Waits on git, so it may answer later; a rejection is `internal error`. */
  epic(repo: string, issue: number): EpicReply | null | Promise<EpicReply | null>;
  /** null for an epic the engine does not know. */
  files(repo: string, issue: number, executionId?: string): FilesReply | null | Promise<FilesReply | null>;
  /** null for an unknown epic or card, or a path that is not in the card's own file list. */
  fileDiff(repo: string, issue: number, section: string, path: string): FileDiffReply | null | Promise<FileDiffReply | null>;
  /** One page of the repos the gh login can push to, and whether there is a next one; rejects when GitHub cannot be read. */
  availableRepos(page: number): Promise<{ repos: AvailableRepo[]; hasMore: boolean }>;
  /** Puts a stopped epic back in motion and resolves once it started; rejects with ResumeRefused when it could not. */
  resumeEpic(repo: string, issue: number, chosen: { author?: string; reviewer?: string; extraReviewers?: Record<string, string>; lead?: string; from?: 'ship' | 'review' | 'fix'; extraRounds?: number; answer?: Answer }): Promise<void>;
  /** Continues one running epic whose agent is not alive and resolves once it was; rejects with RecoverRefused when it could not. It takes no state: the engine reads the epic's own. */
  recoverEpic(repo: string, issue: number): Promise<void>;
  /** Schedules one epic stopped on its quota for when its window comes back; rejects with ResumeRefused when it cannot. */
  waitForQuota(repo: string, issue: number): Promise<void>;
  /** Reads from GitHub what the `epic` reply says of a live epic, without waiting for it; any other epic is left as it is. */
  refreshEpic(repo: string, issue: number): void;
  /** Launches nothing more and calls `done` after the last run; true when there is nothing to wait for, and the caller stops. */
  stopWhenFinished(done: () => void): boolean;
  /** Undoes `stopWhenFinished` and launches what it held; throws ResumeRefused once the stop is under way. */
  keepRunning(): void;
  /** Takes a merged or cancelled epic out of the snapshot's finished list for good; throws DismissRefused for an unknown epic or one that is not closed. Nothing else of the epic is touched. */
  dismissEpic(repo: string, issue: number): void;
  /** Reads the settings again and runs on them; throws ReloadRefused, with the settings as they were, when they are not valid. */
  reload(): void;
};

/** pause, resume, checkNow and tail. Like the panel's keys, a check is started and not waited for: its failure is the engine's to report. */
function control(command: Exclude<z.infer<typeof request>, { cmd: 'snapshot' | 'stop' | Exclude<Capability, 'refreshEpic'> }>, controls: Controls): Reply {
  try {
    if (command.cmd === 'tail') return { id: command.id, ok: true, data: controls.logs(command.executionId, command.lines) };
    if (command.cmd === 'checkNow') void Promise.resolve(controls.poll()).catch((error) => log.error('check now failed', error));
    else if (command.cmd === 'refreshEpic') controls.refreshEpic(command.repo, command.issue);
    else void Promise.resolve(controls.setPaused(command.cmd === 'pause')).catch((error) => log.error(`${command.cmd} failed`, error));
    return { id: command.id, ok: true };
  } catch (error) {
    log.error(`${command.cmd} failed`, error);
    return refused(command.id, 'request.internal', 'internal error');
  }
}

/** The reply to one line; a promise for the requests that wait on GitHub. */
function answer(line: string, snapshot: () => unknown, controls: Controls, stopAfterReply: () => void, stopNow: () => void, subscribe: () => void): Reply | Promise<Reply> {
  let value: unknown;
  try {
    value = JSON.parse(line);
  } catch {
    return refused(null, 'request.invalidJson', 'invalid JSON');
  }
  const parsed = request.safeParse(value);
  if (parsed.success === false) {
    // the id is echoed only when it is a valid one, so the client can match the error
    const given = typeof value === 'object' && value !== null ? id.safeParse((value as { id?: unknown }).id) : null;
    // a refused extraRounds names its field, so `restart --extra-rounds` can say what to fix; other fields stay the generic refusal
    const asked = typeof value === 'object' && value !== null ? (value as { cmd?: unknown; extraRounds?: unknown }) : {};
    const at = given?.success ? given.data : null;
    if (asked.cmd === 'resumeEpic' && 'extraRounds' in asked && extraRounds.safeParse(asked.extraRounds).success === false) return refused(at, 'request.extraRounds', 'invalid request: extraRounds takes a positive whole number');
    return refused(at, 'request.invalid', 'invalid request');
  }
  if (parsed.data.cmd === 'snapshot') {
    try {
      return { id: parsed.data.id, ok: true, data: snapshot() };
    } catch (error) {
      log.error('snapshot failed', error);
      return refused(parsed.data.id, 'request.internal', 'internal error');
    }
  }
  if (parsed.data.cmd === 'sessions') {
    const { id: replyId, repo, issue } = parsed.data;
    try {
      const reply = controls.sessions(repo, issue);
      return reply === null ? refused(replyId, 'epic.unknown', 'unknown epic') : { id: replyId, ok: true, data: reply };
    } catch (error) {
      log.error('sessions failed', error);
      return refused(replyId, 'request.internal', 'internal error');
    }
  }
  // what waits on git answers later: the engine keeps running meanwhile, and this connection's replies keep their order
  if (parsed.data.cmd === 'epic') {
    const { id: replyId, repo, issue } = parsed.data;
    return Promise.resolve()
      .then(() => controls.epic(repo, issue))
      .then(
        (reply): Reply => (reply === null ? refused(replyId, 'epic.unknown', 'unknown epic') : { id: replyId, ok: true, data: reply }),
        (error): Reply => {
          log.error('epic failed', error);
          return refused(replyId, 'request.internal', 'internal error');
        },
      );
  }
  if (parsed.data.cmd === 'files') {
    const { id: replyId, repo, issue, executionId } = parsed.data;
    return Promise.resolve()
      .then(() => controls.files(repo, issue, executionId))
      .then(
        (reply): Reply => (reply === null ? refused(replyId, 'epic.unknown', 'unknown epic') : { id: replyId, ok: true, data: reply }),
        (error): Reply => {
          log.error('files failed', error);
          return refused(replyId, 'request.internal', 'internal error');
        },
      );
  }
  if (parsed.data.cmd === 'fileDiff') {
    const { id: replyId, repo, issue, section, path } = parsed.data;
    return Promise.resolve()
      .then(() => controls.fileDiff(repo, issue, section, path))
      .then(
        // never git's own message: it can name more of the machine than the client should see
        (reply): Reply => (reply === null ? refused(replyId, 'file.unknown', 'unknown file') : { id: replyId, ok: true, data: reply }),
        (error): Reply => {
          log.error('fileDiff failed', error);
          return refused(replyId, 'request.internal', 'internal error');
        },
      );
  }
  if (parsed.data.cmd === 'availableRepos') {
    const { id: replyId, page } = parsed.data;
    // never the reason in the reply: gh's own message can carry more than the client should see
    return Promise.resolve()
      .then(() => controls.availableRepos(page ?? 1))
      .then(
        (data): Reply => ({ id: replyId, ok: true, data }),
        (error): Reply => {
          log.error('availableRepos failed', error);
          return refused(replyId, 'github.unavailable', 'github unavailable');
        },
      );
  }
  if (parsed.data.cmd === 'resumeEpic') {
    const { id: replyId, repo, issue, author, reviewer, extraReviewers, lead, from, extraRounds, answer: given } = parsed.data;
    return Promise.resolve()
      .then(() => controls.resumeEpic(repo, issue, { author, reviewer, extraReviewers, lead, from, extraRounds, answer: given }))
      .then(
        (): Reply => ({ id: replyId, ok: true }),
        (error): Reply => {
          if (error instanceof ResumeRefused) return refused(replyId, error.code, error.reason, error.params);
          log.error('resumeEpic failed', error);
          return refused(replyId, 'request.internal', 'internal error');
        },
      );
  }
  if (parsed.data.cmd === 'waitForQuota') {
    const { id: replyId, repo, issue } = parsed.data;
    return Promise.resolve()
      .then(() => controls.waitForQuota(repo, issue))
      .then(
        (): Reply => ({ id: replyId, ok: true }),
        (error): Reply => {
          if (error instanceof ResumeRefused) return refused(replyId, error.code, error.reason, error.params);
          log.error('waitForQuota failed', error);
          return refused(replyId, 'request.internal', 'internal error');
        },
      );
  }
  if (parsed.data.cmd === 'recoverEpic') {
    const { id: replyId, repo, issue } = parsed.data;
    return Promise.resolve()
      .then(() => controls.recoverEpic(repo, issue))
      .then(
        (): Reply => ({ id: replyId, ok: true }),
        (error): Reply => {
          if (error instanceof RecoverRefused) return refused(replyId, error.code, error.reason, error.params);
          log.error('recoverEpic failed', error);
          return refused(replyId, 'request.internal', 'internal error');
        },
      );
  }
  if (parsed.data.cmd === 'dismissEpic') {
    const { id: replyId, repo, issue } = parsed.data;
    try {
      controls.dismissEpic(repo, issue);
      return { id: replyId, ok: true };
    } catch (error) {
      if (error instanceof DismissRefused) return refused(replyId, error.code, error.reason, error.params);
      log.error('dismissEpic failed', error);
      return refused(replyId, 'request.internal', 'internal error');
    }
  }
  if (parsed.data.cmd === 'reload') {
    try {
      controls.reload();
      return { id: parsed.data.id, ok: true };
    } catch (error) {
      if (error instanceof ReloadRefused) return refused(parsed.data.id, error.code, error.problem, error.params);
      log.error('reload failed', error);
      return refused(parsed.data.id, 'request.internal', 'internal error');
    }
  }
  if (parsed.data.cmd === 'events') {
    const { id: replyId, executionId, after, limit } = parsed.data;
    try {
      const reply = controls.events(executionId, after ?? 0, limit);
      return reply === null ? refused(replyId, 'execution.unknown', 'unknown execution') : { id: replyId, ok: true, data: reply };
    } catch (error) {
      log.error('events failed', error);
      return refused(replyId, 'request.internal', 'internal error');
    }
  }
  if (parsed.data.cmd === 'stopWhenFinished' || parsed.data.cmd === 'keepRunning') {
    const { id: replyId, cmd } = parsed.data;
    try {
      if (cmd === 'keepRunning') controls.keepRunning();
      else if (controls.stopWhenFinished(stopNow)) stopAfterReply();
      return { id: replyId, ok: true };
    } catch (error) {
      if (error instanceof ResumeRefused) return refused(replyId, error.code, error.reason, error.params);
      log.error(`${cmd} failed`, error);
      return refused(replyId, 'request.internal', 'internal error');
    }
  }
  if (parsed.data.cmd === 'subscribe') {
    subscribe();
    return { id: parsed.data.id, ok: true };
  }
  if (parsed.data.cmd !== 'stop') return control(parsed.data, controls);
  stopAfterReply();
  return { id: parsed.data.id, ok: true };
}

/**
 * Tells the subscribed connections that something changed, with no data: the client then reads what it shows (ADR 0076).
 * While someone is subscribed the engine's own state is compared once every `everyMs`, so no place that changes it has to say so, and a burst is one notice.
 * `state` is what the snapshot says and `revision` a number that rises with each write to SQLite, for what only the other replies show.
 */
function changeNotices(state: () => { now?: number }, revision: () => number, everyMs: number) {
  const listeners = new Set<() => void>();
  let timer: NodeJS.Timeout | undefined;
  let last: string | undefined;
  let failing = false;
  const read = () => {
    try {
      const current = state();
      const read = JSON.stringify([revision(), current], (_key, value) => (value === current.now ? undefined : value)); // the clock is no change, wherever the snapshot puts it
      failing = false;
      return read;
    } catch (error) {
      if (failing === false) log.error('the state could not be compared for the change notices', error);
      failing = true;
      return last;
    }
  };
  const look = () => {
    const now = read();
    if (now === last) return;
    last = now;
    for (const tell of listeners) tell();
  };
  const remove = (tell: () => void) => {
    listeners.delete(tell);
    if (listeners.size > 0) return;
    clearInterval(timer);
    timer = undefined;
  };
  return {
    add: (tell: () => void) => {
      listeners.add(tell);
      if (timer) return;
      last = read();
      timer = setInterval(look, everyMs);
      timer.unref();
    },
    remove,
    close: () => clearInterval(timer),
  };
}

/**
 * Opens `control.sock` in the engine's state folder: newline-delimited JSON, a hello on connect and one reply per request. The caller
 * must hold the instance lock: that is what makes any socket file already there a leftover of a crash, safe to replace.
 * A path that does not fit, or a socket that cannot open, is logged and Carrier goes on without it. `close()` is synchronous and removes the file.
 */
export async function startControlServer({ stateDir, snapshot, revision = () => 0, startedAt, controls, stop, noticeEveryMs = 1000 }: { stateDir: string; snapshot: () => unknown; revision?: () => number; startedAt: number; controls: Controls; stop: () => Promise<void>; noticeEveryMs?: number }): Promise<{ close: () => void }> {
  const path = controlSocketIn(stateDir);
  const { fits, bytes } = socketPathFits(path);
  if (fits === false) {
    log.warn(`control socket not opened: ${path} is ${bytes} bytes, the limit is ${maxSocketPathBytes}; use a shorter Carrier folder`);
    return { close: () => {} };
  }
  const hello: EngineHello = { event: 'hello', protocol: protocolVersion, pid: process.pid, startedAt, version, capabilities };
  const notices = changeNotices(snapshot as () => { now?: number }, revision, noticeEveryMs);
  try {
    const listener = await openLocalListener({
      path,
      name: 'control',
      maxLineBytes: MAX_LINE_BYTES,
      hello,
      connect: (connection) => {
        // replies leave in the order the requests came, also when one of them waits on GitHub: each request starts when it arrives
        let replies: Promise<void> = Promise.resolve();
        let writing = false;
        let missed = false;
        // One notice at a time: a client that does not read piles up none, and learns of the last change when it reads again.
        const tell = () => {
          if (connection.destroyed) return;
          if (writing) return void (missed = true);
          writing = true;
          connection.send({ event: 'changed', topic: 'engine' }, () => {
            writing = false;
            if (missed === false) return;
            missed = false;
            tell();
          });
        };
        return {
          closed: () => notices.remove(tell),
          line: (line) => {
            // `stop`: the reply is flushed first, then the shared shutdown runs and ends with the connection closing
            let afterReply: (() => void) | undefined;
            const stopNow = () => void stop().catch((error) => log.error('stop failed', error));
            const stopAfterReply = () => void (afterReply = stopNow);
            const reply = answer(line, snapshot, controls, stopAfterReply, stopNow, () => notices.add(tell));
            replies = replies.then(async () => {
              const message = await reply;
              if (connection.destroyed === false) connection.send(message, afterReply);
            });
          },
        };
      },
    });
    return {
      close: () => {
        notices.close();
        listener.close();
      },
    };
  } catch (error) {
    log.error('control socket not opened', error);
    return { close: () => {} };
  }
}
