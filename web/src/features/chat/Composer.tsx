import { ArrowUpIcon, SquareIcon } from '@/components/icons';
import { useEffect, useSyncExternalStore } from 'react';
import { InputGroupButton } from '@/components/ui/input-group';
import type { OpenConversation } from '../../core/chat/conversations.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { Catalog } from '../../core/host/catalog.ts';
import type { AsideMessages } from '../../core/message/aside.ts';
import type { SendAction } from '../../core/message/composing.ts';
import type { PreferencesStore } from '../../core/preferences/preferences.ts';
import { activityOf } from '../../core/sessions/activity.ts';
import type { ListedSession } from '../../core/sessions/sessions.ts';
import type { UsageStore } from '../../core/usage/usage.ts';
import { AgentOptions } from '../message/AgentOptions.tsx';
import { AsideList } from '../message/AsideList.tsx';
import { MessageFrame } from '../message/MessageFrame.tsx';
import { useSuggestions } from '../message/useSuggestions.ts';
import { titleOf } from '../sessions/session-words.ts';
import { ContextRing } from './ContextRing.tsx';

const locale = navigator.language;
const words: Record<SendAction, string> = { send: copy.chatSend(locale), steer: copy.chatSteer(locale), queue: copy.chatQueue(locale), interrupt: copy.chatInterrupt(locale), stop: copy.chatStop(locale) };
type Props = Pick<OpenConversation, 'box' | 'conversation'> & { sessionId: string; catalog: Catalog; sessions: ListedSession[]; preferences: PreferencesStore; aside: AsideMessages; usage: UsageStore; context?: { tokens: number; window?: number }; otherHost?: string; run(action: Promise<unknown>): void };

/** Where the next message of a session is written, with its agent and options. */
export function Composer({ box, conversation, sessionId, catalog, sessions, preferences, aside, usage, context, otherHost, run }: Props) {
  const written = useSyncExternalStore(box.subscribe, box.state);
  const { session } = useSyncExternalStore(conversation.subscribe, conversation.state);
  const { offers } = useSyncExternalStore(catalog.subscribe, catalog.state);
  const chosen = useSyncExternalStore(preferences.subscribe, preferences.state);
  const suggestions = useSuggestions(box, { text: written.text, references: written.references, commands: box.commands(), offers, sessions, current: sessionId, folder: session?.folder });
  const activity = activityOf(session);
  useEffect(() => void usage.readUnlessRecent(), [usage, activity]); // a turn that ended used some
  const whileWorking = chosen['chat.whileWorking'];
  const action = box.action(whileWorking);
  const isEmpty = written.text.trim() === '' && written.files.length === 0;
  const send = () => run(isEmpty ? Promise.resolve() : box.submit(whileWorking));
  return (
    <MessageFrame
      box={box}
      written={written}
      label={written.quote ? copy.chatReplyPlaceholder(locale) : copy.chatComposerPlaceholder(locale)}
      otherHost={otherHost}
      chosen={chosen}
      suggestions={suggestions}
      send={send}
      escape={() => run(box.escape())}
      tools={
        <>
          <AsideList aside={aside} box={box} empty={isEmpty} origin={titleOf(session ?? { title: null })} />
          <AgentOptions offers={offers} agent={written.agent ?? session?.agent} chooseAgent={box.chooseAgent} options={box.options()} chooseOption={(id, value) => run(box.chooseOption(id, value))} />
        </>
      }
      actions={
        <>
          {chosen['chat.showsContextUsage'] && session && <ContextRing context={context} usage={usage} agent={session.agent} />}
          {action === 'stop' ? (
            <InputGroupButton variant="default" size="icon-sm" aria-label={words.stop} title={words.stop} onClick={() => run(conversation.stopAll())}><SquareIcon className="fill-current" /></InputGroupButton>
          ) : (
            <InputGroupButton type="submit" variant="default" size={action === 'send' ? 'icon-sm' : 'sm'} aria-label={words[action]} title={words[action]} disabled={isEmpty}><ArrowUpIcon />{action !== 'send' && words[action]}</InputGroupButton>
          )}
        </>
      }
    />
  );
}
