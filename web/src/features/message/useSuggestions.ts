import { useId, useState, type KeyboardEvent } from 'react';
import type { ChatCommand, Reference } from '../../../../src/client/connection/protocol.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { CatalogState } from '../../../../src/client/host/catalog.ts';
import { agentMatches, commandMatches, putWord, sessionMatches, tokenFor, wordAt } from '../../../../src/client/message/composing.ts';
import type { NamedHost } from '../../core/app/named-hosts.ts';
import { spokenAge } from '../../core/preferences/time.ts';
import { activityOf } from '../../../../src/client/sessions/activity.ts';
import { baseOf } from '../../core/sessions/rows.ts';
import type { ListedSession } from '../../../../src/client/sessions/sessions.ts';
import { titleOf } from '../sessions/session-words.ts';

const MOST = 20;
export type SuggestionKind = 'skill' | 'command' | 'agent' | 'session' | 'host';
export type Suggestion = {
  id: string;
  kind: SuggestionKind;
  /** What the word began with, quieter before the name. */
  prefix: '/' | '@';
  name: string;
  /** What a command takes after its name. */
  hint?: string;
  detail?: string;
  /** Whose mark goes before an agent. */
  account?: { name: string; harness: string };
  /** What a session does now, when it does something. */
  does?: 'working' | 'waiting' | 'preparing' | 'background';
  /** The mark the person gave a host. */
  icon?: string;
  /** It cannot be taken now: a host that does not answer. */
  isOff?: boolean;
  take(): void;
};
type Box = { setText(text: string): void; pick(reference: Reference): void };
type Has = { text: string; references: Reference[]; commands: ChatCommand[]; offers: CatalogState['offers']; sessions: ListedSession[]; current?: string; folder?: string; /** The other hosts the message can name. */ hosts: NamedHost[] };

const locale = navigator.language;
const doing = { working: copy.chatReachWorking(locale), background: copy.chatReachWorking(locale), waiting: copy.chatReachWaiting(locale), preparing: copy.chatReachPreparing(locale) };
const harnessWords = (harness: string) => harness.charAt(0).toUpperCase() + harness.slice(1);
/** What tells one session from another: what it does, where it is, its id and when it moved. */
function sessionFacts(session: ListedSession): Pick<Suggestion, 'detail' | 'does'> {
  const activity = activityOf(session);
  const does = activity === 'idle' ? undefined : activity;
  return { does, detail: [does && doing[does], baseOf(session).split('/').filter(Boolean).at(-1), session.id.slice(0, 8), spokenAge(session.lastActiveAt, Date.now(), locale)].filter(Boolean).join(' · ') };
}

/** What the word at the cursor can be: a command after `/`, an agent or a session after `@`. The keys act on it while it shows. */
export function useSuggestions(box: Box, { text, references, commands, offers, sessions, current, folder, hosts }: Has) {
  const [cursor, setCursor] = useState(0);
  const [at, setAt] = useState(0);
  const [tab, setTab] = useState<SuggestionKind>();
  const [closed, setClosed] = useState<string>();
  const list = useId();
  const [command, mention] = [wordAt(text, cursor, '/'), wordAt(text, cursor, '@')];
  const word = command ?? mention;
  const put = (words: string) => {
    const next = putWord(text, word!, words);
    box.setText(next.text);
    setCursor(next.cursor);
    requestAnimationFrame(() => (document.getElementById('message') as HTMLTextAreaElement | null)?.setSelectionRange(next.cursor, next.cursor)); // the box leaves it at the end
  };
  const refer = (reference: Reference) => {
    box.pick(reference);
    put(reference.token);
  };
  const items: Suggestion[] = word === undefined ? [] : command
    ? commandMatches(commands, command.query).map(({ id, kind, name, description, argumentHint }) => ({ id, kind, prefix: '/', name, hint: argumentHint, detail: description, take: () => put(`/${name}`) }))
    : [
        ...agentMatches(offers?.agents ?? [], mention!.query).map(({ name, harness, account }): Suggestion => ({ id: `agent ${name}`, kind: 'agent', prefix: '@', name, detail: harnessWords(harness), account: offers?.accounts.find((one) => one.name === (account ?? name)) ?? { name, harness }, take: () => refer({ kind: 'agent', agent: name, token: tokenFor(name, name, references) }) })),
        ...hosts.filter(({ name }) => name.toLowerCase().includes(mention!.query.toLowerCase())).map(({ serverId, name, icon, answers }): Suggestion => ({ id: `host ${serverId}`, kind: 'host', prefix: '@', name, icon, isOff: answers === false, detail: answers ? copy.chatSuggestionsHost(locale) : copy.serversReachUnreachable(locale), take: () => refer({ kind: 'host', serverId, name, token: tokenFor(name, serverId, references) }) })),
        ...sessionMatches(sessions, mention!.query, { current, folder }).map((session): Suggestion => ({ id: session.id, kind: 'session', prefix: '@', name: titleOf(session), ...sessionFacts(session), take: () => refer({ kind: 'session', sessionId: session.id, token: tokenFor(titleOf(session), session.id, references) }) })),
      ];
  const key = word && `${command ? '/' : '@'}${word.start}`;
  const isOpen = key !== undefined && key !== closed && (command === undefined || commands.length > 0);
  const tabs: SuggestionKind[] = command ? ['skill', 'command'] : ['agent', 'session', ...(offers?.allowedHosts ? ['host' as const] : [])];
  const only = tab && tabs.includes(tab) ? tab : undefined;
  const shown = isOpen ? items.filter(({ kind }) => only === undefined || kind === only).slice(0, MOST) : [];
  const chooseTab = (next: SuggestionKind | undefined) => {
    setTab(next);
    setAt(0);
  };
  const open = shown.filter(({ isOff }) => isOff !== true); // the keys pass over the others
  const marked = open[Math.min(at, open.length - 1)];
  const press = ({ key: pressed, shiftKey }: KeyboardEvent): boolean => {
    if (isOpen === false) return false;
    if (pressed === 'Tab' && shiftKey) {
      const all = [undefined, ...tabs];
      chooseTab(all[(all.indexOf(only) + 1) % all.length]);
      return true;
    }
    if (pressed === 'Escape') {
      setClosed(key);
      return true;
    }
    if (marked === undefined) return false;
    const run = { ArrowDown: () => setAt((at + 1) % open.length), ArrowUp: () => setAt((at - 1 + open.length) % open.length), Enter: marked.take, Tab: marked.take }[pressed];
    if (run === undefined || shiftKey) return false;
    run();
    return true;
  };
  return {
    list,
    /** What was typed of it, to light it up in the names. */
    query: word?.query ?? '',
    isOpen,
    /** What the list can be narrowed to, and what it is. */
    tabs,
    tab: only,
    chooseTab,
    shown,
    marked,
    press,
    optionId: (id: string) => `${list}${id}`,
    moved: (to: number) => {
      setCursor(to);
      setAt(0);
      if (closed !== undefined && word === undefined) setClosed(undefined);
    },
  };
}
export type Suggestions = ReturnType<typeof useSuggestions>;
