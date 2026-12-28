import { createScopedLogger } from '@ashulab/universal-logger';
import type { Socket } from 'node:net';
import type { OpenTransport } from '../../web/src/connection/transport.ts';
import { audioClient } from '../../web/src/core/audio/client.ts';
import { speechEngine } from '../../web/src/core/call/audio-engine.ts';
import { callStore, phaseWords } from '../../web/src/core/call/call.ts';
import type { CallHost } from '../../web/src/core/call/operator.ts';
import { catalogStore } from '../../web/src/core/host/catalog.ts';
import { hostConnection } from '../../web/src/core/host/host.ts';
import { preferencesStore, type Memory } from '../../web/src/core/preferences/preferences.ts';
import { sessionsStore } from '../../web/src/core/sessions/sessions.ts';
import { ChatRefused } from '../sessions/runner.ts';
import { phoneAudio } from './phone.ts';
import type { CallNotice, CallRequest } from './requests.ts';
import { callSettings } from './settings.ts';

const log = createScopedLogger('call');

/** A service of this machine, over its Unix socket. */
export const localTransport = (reach: (service: 'sessions' | 'audio') => Promise<Socket | null>): OpenTransport => (service, on) => {
  let socket: Socket | undefined;
  let isClosed = false;
  const waiting: string[] = [];
  const ended = (why: 'lost' | 'noService') => {
    if (isClosed) return;
    isClosed = true;
    on.ended(why);
  };
  void (async () => {
    const opened = service === 'engine' ? null : await reach(service);
    if (opened === null) return ended('noService');
    if (isClosed) return void opened.destroy();
    socket = opened;
    let pending = '';
    socket.setEncoding('utf8');
    socket.on('data', (chunk: string) => {
      pending += chunk;
      for (let at = pending.indexOf('\n'); at >= 0 && isClosed === false; at = pending.indexOf('\n')) {
        const line = pending.slice(0, at);
        pending = pending.slice(at + 1);
        on.message(line);
      }
    });
    socket.on('error', () => {}); // `close` follows
    socket.on('close', () => ended('lost'));
    for (const line of waiting.splice(0)) socket.write(`${line}\n`);
  })();
  return {
    send: (message) => void (socket === undefined ? waiting.push(message) : socket.write(`${message}\n`)),
    close: () => {
      isClosed = true;
      socket?.destroy();
    },
  };
};

const LISTS_MS = 15_000;

/** Holds the calls of phones, one at a time: the call is the one of the web page (`web/src/core/call`), with a phone in place of its microphone and speaker. `memory` keeps what is chosen for them. */
export function callService(open: OpenTransport, memory: Memory) {
  const connection = hostConnection(open);
  const host: CallHost = { connection, sessions: sessionsStore(connection), catalog: catalogStore(connection) };
  const audio = audioClient(open);
  const preferences = preferencesStore(memory);
  const settings = callSettings({ host, audio, preferences });
  host.sessions.start();
  host.catalog.start();
  connection.start();
  /** The client whose call it is. */
  let caller: object | undefined;

  /** The lists a call begins from. */
  const listsRead = () =>
    new Promise<void>((resolve, reject) => {
      const look = () => {
        if (host.sessions.state().loaded === false || host.catalog.state().offers === undefined) return;
        done();
        resolve();
      };
      const timer = setTimeout(() => {
        done();
        reject(new ChatRefused('call.noSessions', 'the sessions service does not answer'));
      }, LISTS_MS);
      const leave = [host.sessions.subscribe(look), host.catalog.subscribe(look)];
      const done = () => {
        clearTimeout(timer);
        for (const one of leave) one();
      };
      look();
    });

  function connect(send: (notice: CallNotice) => void) {
    const me = {};
    let calls: ReturnType<typeof callStore> | undefined;
    let phone: ReturnType<typeof phoneAudio> | undefined;
    let isGone = false;

    const start = async (locale: string) => {
      if (caller !== undefined && caller !== me) throw new ChatRefused('call.taken', 'another device is in a call with this host');
      if (calls !== undefined) return;
      caller = me;
      try {
        await listsRead();
      } catch (error) {
        caller = undefined;
        throw error;
      }
      if (isGone) return;
      const mine = (phone = phoneAudio(send));
      const store = (calls = callStore({ host, preferences, locale, isShown: () => false, engine: speechEngine({ client: audio, microphone: mine.microphone, speaker: mine.speaker, preferences, locale }) }));
      const messageBox = preferences.state()['call.messageBox'];
      let shown = '';
      const tell = () => {
        const { phase, muted, answeredAt, caption, request, problem } = store.state();
        const notice: CallNotice = { event: 'state', phase, words: phaseWords({ phase, problem }, locale), muted, answeredAt, caption: caption?.text, asks: request && [request.tool, request.arg].filter(Boolean).join(': '), messageBox };
        const text = JSON.stringify(notice);
        if (text === shown) return;
        shown = text;
        send(notice);
        if (phase === 'stopped') log.warn('a call stopped', { kind: problem?.name });
      };
      store.subscribe(tell);
      tell();
      void store.start(() => true); // the phone downloads nothing: what is missing is downloaded here
    };
    const end = () => {
      calls?.hangUp();
      calls = phone = undefined;
      if (caller === me) caller = undefined;
    };

    return {
      async handle(request: CallRequest): Promise<unknown> {
        switch (request.cmd) {
          case 'start':
            return start(request.locale);
          case 'hear':
            return phone?.hear(request.sound);
          case 'mute':
            return calls?.setMuted(request.on);
          case 'write':
            return calls?.write(request.text);
          case 'answer':
            return calls?.answer(request.allow);
          case 'hangUp':
            return end();
          case 'settings':
            await listsRead();
            return settings.read(request.locale);
          case 'change':
            await listsRead();
            return settings.change(request);
          case 'sample':
            return settings.sample(request);
        }
      },
      close: () => {
        isGone = true;
        end();
      },
    };
  }
  return {
    connect,
    close: () => {
      host.sessions.stop();
      host.catalog.stop();
      connection.stop();
    },
  };
}
