import { SILENCE } from '../audio/bands.ts';
import { audioChoice } from '../audio/choices.ts';
import { sizeWords } from '../audio/size.ts';
import { store } from '../base/store.ts';
import type { ConversationStore } from '../chat/conversation.ts';
import type { PreferencesStore } from '../preferences/preferences.ts';
import * as copy from '../copy/copy.generated.ts';
import { activityOf } from '../sessions/activity.ts';
import type { CallAudio, CallEngine, Heard, MissingModel } from './engine.ts';
import { callName } from './log.ts';
import { liveCall, type LiveState } from './live.ts';
import { callAgents, dial, lastCall, type CallHost } from './operator.ts';
import { callLanguage } from './language.ts';

/** No agent of this machine can take a call. */
export class NoAgent extends Error {}

export type CallState = Omit<LiveState, 'phase'> & {
  /** `stopped` keeps why until the person hangs up. */
  phase: 'off' | 'preparing' | 'stopped' | LiveState['phase'];
  problem?: Error;
  /** While its models are downloaded: how much is on the disk, from 0 to 1. */
  downloaded?: number;
};
/** What a call says it is doing. */
export function phaseWords({ phase, problem, downloaded }: Pick<CallState, 'phase' | 'problem' | 'downloaded'>, locale: string): string {
  if (phase === 'off') return '';
  if (phase === 'preparing' && downloaded !== undefined) return copy.callsVoiceDownloading(locale, { percent: String(Math.floor(downloaded * 100)) });
  if (phase === 'stopped') return copy.callsStopped(locale, { reason: problem instanceof NoAgent ? copy.callsNoProvider(locale) : (problem?.message ?? '') });
  // the mark moves with the voice: the word does not change each time the person takes a breath
  const words = { preparing: copy.callsPreparing, calling: copy.callsCalling, listening: copy.callsListening, hearing: copy.callsListening, thinking: copy.callsThinking, speaking: copy.callsSpeaking, muted: copy.callsMuted };
  return words[phase](locale);
}
/** What is asked before the models of a call are downloaded: each one with what it is for and its size. */
export type DownloadQuestion = { title: string; once: string; models: { name: string; use: string; size: string }[]; privacy: string };
export function downloadQuestion(missing: MissingModel[], language: string, locale: string): DownloadQuestion {
  return {
    title: copy.callsDownloadTitle(locale, { count: missing.length }),
    once: copy.callsDownloadOnce(locale, { language: new Intl.DisplayNames(locale, { type: 'language' }).of(language) ?? language }),
    models: missing.map(({ name, does, bytes }) => ({ name, use: does === 'hears' ? copy.callsDownloadHears(locale) : copy.callsDownloadSpeaks(locale), size: sizeWords(bytes, locale) })),
    privacy: copy.callsDownloadPrivacy(locale),
  };
}
/** The same as plain text, for a dialog of the system. */
export const downloadWords = ({ title, once, models, privacy }: DownloadQuestion) =>
  [title, [once, ...models.map(({ name, use, size }) => `• ${name} · ${use} · ${size}`)].join('\n'), privacy].join('\n\n');

const off = { phase: 'off', muted: false, answeredAt: undefined, request: undefined, caption: undefined, problem: undefined, downloaded: undefined } satisfies CallState;

type Parts = {
  /** This machine: a call hears of its sessions only. */
  host: CallHost;
  preferences: PreferencesStore;
  /** This client's language. */
  locale: string;
  /** Absent, there are no calls here. */
  engine?: CallEngine;
  /** Whether the conversation of the call is on screen, where what it asks for can be answered. */
  isShown(sessionId: string): boolean;
};

/** The voice call: the person talks with Carrier, whose agent is a session of its own. The rules of the Mac app's (`docs/macos/calls.md`). */
export function callStore({ host, preferences, locale, engine, isShown }: Parts) {
  const { state, set, subscribe } = store<CallState>(off);
  type Call = { audio?: CallAudio; live?: ReturnType<typeof liveCall>; sessionId?: string; conversation?: ConversationStore };
  let call: Call | undefined;
  let settling: (() => void) | undefined;

  const language = () => callLanguage(preferences.state()['call.language'], locale);

  /** With no call and its conversation off the screen nobody would see its agent ask for permission: the turn that asks is stopped. */
  const settle = (sessionId: string, conversation: ConversationStore) => {
    const look = () => {
      const { session, approvals } = conversation.state();
      const asks = approvals.length > 0;
      if (activityOf(session) !== 'idle' && (asks === false || isShown(sessionId))) return;
      if (asks) void conversation.interrupt().catch(() => {});
      settling?.();
    };
    const every = setInterval(look, 1000);
    settling = () => {
      clearInterval(every);
      conversation.stop();
      settling = undefined;
    };
    look();
  };
  /** Writes in the history how long the call lasted and what it was about. */
  const keep = async (sessionId: string, answeredAt: number, said: string[]) => {
    const name = callName(said);
    await host.connection.ask('endCall', { sessionId, seconds: Math.floor((Date.now() - answeredAt) / 1000) });
    if (name !== undefined) await host.connection.ask('rename', { sessionId, title: name.slice(0, 200) });
  };
  const end = (last: Partial<CallState> = {}) => {
    const { live, audio, sessionId, conversation } = call ?? {};
    const { answeredAt } = state();
    call = undefined;
    if (live && sessionId !== undefined && answeredAt !== undefined) void keep(sessionId, answeredAt, live.said()).catch(() => {}); // the history shows no length
    if (live) live.end();
    else audio?.close();
    set({ ...off, ...last });
    if (sessionId !== undefined && conversation !== undefined) settle(sessionId, conversation);
  };

  const begin = async (mine: Call, engine: CallEngine, mayDownload: (question: DownloadQuestion) => Promise<boolean> | boolean) => {
    const isGone = () => call !== mine;
    const { 'call.provider': provider, 'call.model': model, 'call.voice': voice } = preferences.state();
    const agents = callAgents(host.catalog.state());
    const agent = agents.find(({ name }) => name === provider) ?? agents[0];
    if (agent === undefined) throw new NoAgent('no agent of this machine can take a call');
    const spoken = language();
    const missing = await engine.missing(spoken);
    if (isGone()) return;
    if (missing.length > 0) {
      const isAgreed = await mayDownload(downloadQuestion(missing, spoken, locale));
      if (isGone()) return;
      if (isAgreed === false) return end();
      await engine.ready(spoken, (downloaded) => isGone() || set({ downloaded })); // nothing is opened while a download lasts
      if (isGone()) return;
      set({ downloaded: undefined });
    }
    const failed = (cause: Error) => void (isGone() || end({ phase: 'stopped', problem: cause }));
    const heard: Heard = {
      began: () => mine.live?.heard.began(),
      talking: (words) => mine.live?.heard.talking(words),
      nothing: () => mine.live?.heard.nothing(),
      said: (words) => mine.live?.heard.said(words),
      failed,
    };
    const chosen = preferences.state();
    const opening = engine.open({ language: spoken, voice, input: audioChoice(chosen, 'input', 'call'), output: audioChoice(chosen, 'output', 'call') }, heard).then((audio) => {
      mine.audio = audio;
      if (isGone()) audio.close();
      return audio;
    });
    const dialing = dial(host, { agent: agent.name, model, language: spoken }).then((line) => {
      [mine.sessionId, mine.conversation] = [line.sessionId, line.conversation];
      if (isGone()) settle(line.sessionId, line.conversation);
      return line;
    });
    const [audio, line] = await Promise.all([opening, dialing, engine.ready(spoken)]);
    if (isGone()) return;
    set({ phase: 'calling' });
    mine.live = liveCall({ host, ...line, audio, language: spoken, set, state: state as () => LiveState, failed });
  };

  return {
    state,
    subscribe,
    /** Whether there can be calls here. */
    isAvailable: engine !== undefined,
    language,
    /** Calls with what the Calls page of Settings says. */
    start: async (mayDownload: Parameters<typeof begin>[2]) => {
      if (engine === undefined || call !== undefined) return;
      settling?.();
      const mine: Call = {};
      call = mine;
      set({ ...off, phase: 'preparing' });
      try {
        await begin(mine, engine, mayDownload);
      } catch (error) {
        if (call === mine) end({ phase: 'stopped', problem: error as Error });
      }
    },
    /** Hangs up, and takes away why one stopped. */
    hangUp: () => end(),
    /** What sounds in it now, asked for each time it is drawn. */
    voice: () => call?.audio?.voice() ?? SILENCE,
    /** Tells its agent something with no voice. */
    write: async (words: string) => call?.live?.write(words),
    setMuted: (muted: boolean) => call?.live?.mute(muted),
    /** Allows what its agent asks for, or not. A question is answered in the conversation. */
    answer: async (allow: boolean) => {
      const { request } = state();
      const choice = request?.choices.find((one) => one.allow === allow);
      if (request && choice) await call?.conversation?.answer(request.approvalId, choice.id);
    },
    /** The session of the call, or of the last one, to see its conversation. */
    sessionId: () => call?.sessionId ?? lastCall(host.sessions.state())?.id,
  };
}
export type Calls = ReturnType<typeof callStore>;
