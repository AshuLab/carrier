import { useEffect, useMemo, useState } from 'react';
import type { PlanRequest } from '../../../../src/client/connection/protocol.ts';
import type { OpenConversation } from '../../core/chat/conversations.ts';
import type { Host, Hosts } from '../../core/app/hosts.ts';
import type { SessionThere } from '../../core/chat/feed/handed.ts';
import type { Navigation, OpenSession } from '../../core/app/navigation.ts';
import type { Dictation } from '../../core/dictation/dictation.ts';
import type { LinkAction } from '../../core/files/links.ts';
import type { AsideMessages } from '../../core/message/aside.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import type { SessionRow } from '../../core/sessions/rows.ts';
import { Conversation } from './Conversation.tsx';

/** Another host of this client, by the id its server says: what it is called and what can be opened there. */
export type Elsewhere = (serverId: string) => { name: string; open(sessionId: string): void } | undefined;
export type ConversationProps = {
  host: Host;
  hosts: Hosts;
  /** Its name, when it is not this machine. */
  otherHost?: string;
  where: Navigation;
  preferences: PreferencesStore;
  aside: AsideMessages;
  dictation: Dictation;
  openSession: OpenSession;
  /** Its line of the sidebar, once the list is here. */
  row?: SessionRow;
  /** Opens a file of this machine in its program, or shows it in its folder; absent for a session of another. */
  openHere?(action: Extract<LinkAction, { do: 'open' | 'show' }>): Promise<unknown>;
  /** Asks about these words in a session of its own. */
  askApart?(words: string): void;
  cancelled(plan: PlanRequest): void;
  open(sessionId: string): void;
  elsewhere: Elsewhere;
  there: SessionThere;
};

/** A session: it is followed while it is on screen. */
export function ConversationPage(props: ConversationProps) {
  const { host: { conversations: all }, openSession: { sessionId, typedSince } } = props;
  const [shown, setShown] = useState<OpenConversation>();
  useEffect(() => {
    const opened = all.show(sessionId);
    if (typedSince && opened.box.state().text === '') opened.box.setText(typedSince);
    setShown(opened);
    return () => all.hide(sessionId);
  }, [all, sessionId, typedSince]);
  return useMemo(() => shown && <Conversation {...props} {...shown} />, [props, shown]);
}
