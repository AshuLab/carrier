import type { EventsReply } from '../../connection/protocol.ts';
import type { ConversationStore } from '../chat/conversation.ts';
import { activityOf } from '../sessions/activity.ts';
import type { ListedSession } from '../sessions/sessions.ts';
import type { CallAudio, Heard } from './engine.ts';
import { callPhrases, type CallLanguage } from './language.ts';
import { answersAfter, failureAfter, reachable, tell, type CallHost } from './operator.ts';
import { spokenText } from './spoken-text.ts';
import { callVoice } from './voice.ts';
import { cuttingIn, isAttention, isMurmur, isStopOrder, isUnfinished, takesTheWord } from './words.ts';

export type Phase = 'calling' | 'listening' | 'hearing' | 'thinking' | 'speaking' | 'muted';
export type LiveState = {
  phase: Phase;
  muted: boolean;
  /** When its first word was heard. */
  answeredAt?: number;
  /** What the agent waits for the person to allow or answer. */
  request?: EventsReply['approvals'][number];
  /** The sentence that sounds, and the sessions it tells about when it is their news. */
  caption?: { about?: string; text: string };
};

const TICK_MS = 60;
/** How long the rest of a sentence left in the middle is waited for, and an answer before the call says that it looks. */
const REST_MS = 1500;
/** A quiet phase shows only once it lasts, so the gap between two sentences is none. */
const QUIET_MS = 350;
/** The voice leaks a little into the microphone until the echo canceller learns the room. */
const LEAK_MS = 500;
/** The sessions whose news are told at once. */
const NEWS = 4;

type Parts = { host: CallHost; sessionId: string; conversation: ConversationStore; audio: CallAudio; language: CallLanguage; set(state: Partial<LiveState>): void; state(): LiveState; /** The call cannot go on. */ failed(cause: Error): void };

/** One call while it lasts: what the person says goes to its agent, what the agent writes is said, and the other sessions' news are told when nobody is talking. */
export function liveCall({ host, sessionId, conversation, audio, language, state, set, failed }: Parts) {
  const phrases = callPhrases[language];
  let isOver = false;
  /** The last event that was read. */
  let seen = 0;
  /** What the person said, to name the call by. */
  const saidSoFar: string[] = [];
  let isHearing = false;
  let cuts = cuttingIn(language);
  /** A sentence the person left in the middle, sent by itself when the rest does not come. */
  let half: { words: string; wait?: ReturnType<typeof setTimeout> } | undefined;
  let askedAt: number | undefined;
  let isAcknowledged = true;
  /** The message being written was talked over: the rest of it stays on screen only. */
  let isTalkedOver = false;
  let spoken = spokenText();
  let news: string[] = [];
  let telling: string | undefined;
  let isTelling = false;
  let quiet: { phase: Phase; since: number } | undefined;

  const voice = callVoice(audio, { answering: () => (askedAt = undefined), failed: () => {} }); // a sentence that cannot be said is in the conversation
  const isBusy = () => ['working', 'waiting', 'preparing'].includes(activityOf(conversation.state().session));
  const isWriting = () => conversation.state().streaming !== '';
  const others = () => host.sessions.state().sessions.filter(({ id, parentSessionId }) => id !== sessionId && parentSessionId === null);
  const statesNow = () => new Map(others().map(({ id, state: now }): [string, ListedSession['state']] => [id, now]));
  let states = statesNow();

  const send = async (said: string) => {
    const cut = voice.unsaid().find(({ answer }) => answer);
    voice.drop();
    isTalkedOver = isWriting();
    if (isStopOrder(said, language)) {
      if (isBusy()) await conversation.interrupt().catch(() => {}); // the turn that goes on says that it was not stopped
      if (isOver === false) voice.say(phrases.stopped);
      return;
    }
    [askedAt, isAcknowledged, telling] = [Date.now(), false, undefined];
    saidSoFar.push(said);
    try {
      await tell(conversation, cut === undefined ? said : `(I talked over you. I did not hear from "${cut.text}" on.)\n\n${said}`, reachable(host.sessions.state()));
    } catch (error) {
      if (isOver) return;
      askedAt = undefined;
      isAcknowledged = true;
      voice.say(phrases.notSent((error as Error).message));
    }
  };
  const sendLater = (words: string) => {
    clearTimeout(half?.wait);
    half = { words, wait: setTimeout(() => ((half = undefined), void send(words)), REST_MS) };
  };
  const said = (words: string) => {
    isHearing = false;
    const over = voice.unsaid().map(({ text }) => text);
    // a noise or "ajá" over the voice lets it go on, unless "sí" answers what it had asked or it ends a sentence left in the middle
    const isAnswer = isAttention(words, language) && over.some((text) => text.endsWith('?'));
    if (half === undefined && over.length > 0 && takesTheWord(words, over, language) === false && isAnswer === false) return voice.goOn();
    const whole = [half?.words, words].filter(Boolean).join(' ');
    clearTimeout(half?.wait);
    half = undefined;
    if (isUnfinished(whole, language) === false || isStopOrder(whole, language)) return void send(whole);
    voice.hold();
    sendLater(whole);
  };

  const listen = () => {
    const now = conversation.state();
    if (now.session?.preparation === 'failed') {
      const step = now.events.findLast((event) => event.kind === 'step' && event.status === 'failed');
      return failed(new Error(step?.kind === 'step' ? step.detail : undefined));
    }
    const [request] = now.approvals;
    if (request !== undefined && state().request === undefined) voice.say(phrases.allowMe);
    if (request?.approvalId !== state().request?.approvalId) set({ request });
    const failure = failureAfter(now.events, seen);
    if (failure !== undefined) {
      [isAcknowledged, askedAt] = [true, undefined];
      voice.say(phrases.failed(failure));
    }
    const sentences: string[] = [];
    const take = (text: string, done: boolean) => {
      const next = spoken(text, done);
      if (isTalkedOver === false) sentences.push(...next);
    };
    for (const text of answersAfter(now.events, seen)) {
      take(text, true);
      [spoken, isTalkedOver] = [spokenText(), false];
    }
    seen = Math.max(seen, now.events.at(-1)?.id ?? 0);
    take(now.streaming, false);
    if (sentences.length === 0) return;
    isAcknowledged = true;
    voice.answer(sentences);
  };
  /** A turn is over when its session stops working: what its agent writes between tools is no news. */
  const compare = () => {
    const next = statesNow();
    for (const [id, now] of next) {
      const was = states.get(id);
      if (was !== undefined && was !== now && (now === 'idle' || now === 'waiting_approval') && news.includes(id) === false) news.push(id);
    }
    states = next;
  };
  const isQuiet = () => isHearing === false && half === undefined && voice.isHeld() === false && isBusy() === false && voice.isDue() === false && voice.isSounding() === false;
  const tellNews = async () => {
    if (news.length === 0 || isTelling || state().answeredAt === undefined || askedAt !== undefined || isQuiet() === false) return;
    const about = news.splice(0, NEWS);
    const told = others().filter(({ id }) => about.includes(id));
    telling = told.flatMap(({ title }) => title ?? []).join(', ');
    isTelling = true;
    try {
      await host.connection.ask('tellCall', { sessionId, about });
      await conversation.refresh(); // its turn is open, so the next news wait
    } catch {
      if (isOver) return;
      for (const { title, state: now } of told) {
        const named = title || phrases.untitled;
        voice.say(now === 'waiting_approval' ? phrases.needsYou(named) : phrases.finished(named));
      }
    } finally {
      isTelling = false;
    }
  };

  const phaseNow = (): Phase => {
    if (voice.isSounding()) return 'speaking'; // a noise over the voice changes nothing: the person has the word once it stops
    if (isHearing) return 'hearing';
    if (voice.isDue()) return state().phase === 'speaking' ? 'speaking' : 'thinking';
    if (isBusy() || half !== undefined || (askedAt !== undefined && Date.now() - askedAt < 3000)) return 'thinking';
    return state().muted ? 'muted' : 'listening';
  };
  const show = () => {
    const phase = phaseNow();
    const now = Date.now();
    if (phase === state().phase) quiet = undefined;
    else if (quiet?.phase !== phase) quiet = { phase, since: now };
    const isSteady = (phase === 'listening' || phase === 'thinking') === false || now - (quiet?.since ?? now) >= QUIET_MS;
    if (phase !== state().phase && isSteady) set({ phase, ...(phase === 'speaking' && state().answeredAt === undefined && { answeredAt: now }) });
    const line = voice.line();
    const caption = state().phase !== 'speaking' ? undefined : line === undefined ? state().caption : { ...(telling && { about: telling }), text: line.text };
    if (caption?.text !== state().caption?.text || caption?.about !== state().caption?.about) set({ caption });
  };
  const tick = setInterval(() => {
    if (askedAt !== undefined && isAcknowledged === false && isHearing === false && Date.now() - askedAt > REST_MS) {
      isAcknowledged = true;
      voice.say(phrases.moments[Math.floor(Math.random() * phrases.moments.length)]!);
    }
    void tellNews();
    show();
  }, TICK_MS);
  const leave = [conversation.subscribe(listen), host.sessions.subscribe(compare)];
  const heard: Omit<Heard, 'failed'> = {
    began: () => {
      if (state().muted) return;
      isHearing = true;
      cuts = cuttingIn(language);
      clearTimeout(half?.wait);
    },
    talking: (words) => {
      const over = voice.unsaid().map(({ text }) => text);
      if (state().muted || voice.isHeld() || over.length === 0) return;
      const since = audio.soundingSince();
      if (since !== undefined && Date.now() - since < LEAK_MS) return;
      if (cuts(words, over)) voice.hold();
      else if (isMurmur(words, language) === false) audio.duck(true);
    },
    nothing: () => {
      if (state().muted) return;
      isHearing = false;
      voice.goOn();
      if (half !== undefined) sendLater(half.words);
    },
    said: (words) => void (state().muted || said(words)),
  };
  queueMicrotask(() => void (isOver || listen())); // the greeting can be there already
  return {
    heard,
    said: () => saidSoFar,
    /** What the person writes is as what they say: it takes the word, and is answered out loud. */
    write: (words: string) => {
      clearTimeout(half?.wait);
      half = undefined;
      return send(words);
    },
    mute: (muted: boolean) => {
      audio.mute(muted);
      set({ muted });
      isHearing = false;
      voice.goOn();
      if (half !== undefined) sendLater(half.words);
    },
    end: () => {
      isOver = true;
      clearInterval(tick);
      clearTimeout(half?.wait);
      for (const one of leave) one();
      audio.close();
    },
  };
}
