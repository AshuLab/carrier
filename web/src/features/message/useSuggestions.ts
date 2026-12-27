import { useId, useState, type KeyboardEvent } from 'react';
import type { ChatCommand, Reference } from '../../connection/protocol.ts';
import type { CatalogState } from '../../core/host/catalog.ts';
import { agentMatches, commandMatches, putWord, sessionMatches, tokenFor, wordAt } from '../../core/message/composing.ts';
import type { ListedSession } from '../../core/sessions/sessions.ts';
import { titleOf } from '../sessions/session-words.ts';

const MOST = 20;
export type Suggestion = { id: string; words: string; detail?: string; take(): void };
type Box = { setText(text: string): void; pick(reference: Reference): void };
type Has = { text: string; references: Reference[]; commands: ChatCommand[]; offers: CatalogState['offers']; sessions: ListedSession[]; current?: string; folder?: string };

/** What the word at the cursor can be: a command after `/`, an agent or a session after `@`. The keys act on it while it shows. */
export function useSuggestions(box: Box, { text, references, commands, offers, sessions, current, folder }: Has) {
  const [cursor, setCursor] = useState(0);
  const [at, setAt] = useState(0);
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
    ? commandMatches(commands, command.query).map(({ id, name, description }) => ({ id, words: `/${name}`, detail: description, take: () => put(`/${name}`) }))
    : [
        ...agentMatches(offers?.agents ?? [], mention!.query).map(({ name, harness }) => ({ id: `agent ${name}`, words: name, detail: harness, take: () => refer({ kind: 'agent', agent: name, token: tokenFor(name, name, references) }) })),
        ...sessionMatches(sessions, mention!.query, { current, folder }).map((session) => ({ id: session.id, words: titleOf(session), detail: session.agent, take: () => refer({ kind: 'session', sessionId: session.id, token: tokenFor(titleOf(session), session.id, references) }) })),
      ];
  const key = word && `${command ? '/' : '@'}${word.start}`;
  const shown = key === undefined || key === closed ? [] : items.slice(0, MOST);
  const marked = shown[Math.min(at, shown.length - 1)];
  const press = ({ key: pressed, shiftKey }: KeyboardEvent): boolean => {
    if (marked === undefined) return false;
    const run = { ArrowDown: () => setAt((at + 1) % shown.length), ArrowUp: () => setAt((at - 1 + shown.length) % shown.length), Enter: marked.take, Tab: marked.take, Escape: () => setClosed(key) }[pressed];
    if (run === undefined || shiftKey) return false;
    run();
    return true;
  };
  return {
    list,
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
