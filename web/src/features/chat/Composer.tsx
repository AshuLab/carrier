import { SquareIcon } from '@/components/icons';
import { useEffect, useSyncExternalStore } from 'react';
import { InputGroupButton } from '@/components/ui/input-group';
import type { OpenConversation } from '../../core/chat/conversations.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { runsOnLocalModel } from '../../core/message/agent-menu.ts';
import type { Dictation } from '../../core/dictation/dictation.ts';
import type { Host, Hosts } from '../../core/app/hosts.ts';
import type { AsideMessages } from '../../core/message/aside.ts';
import type { SendAction } from '../../../../src/client/message/composing.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { activityOf } from '../../../../src/client/sessions/activity.ts';
import type { ListedSession } from '../../../../src/client/sessions/sessions.ts';
import { AgentMenu } from '../message/AgentMenu.tsx';
import { MessageFrame } from '../message/MessageFrame.tsx';
import { SendButton } from '../message/SendButton.tsx';
import { useNamedHosts } from '../message/useNamedHosts.ts';
import { useSuggestions } from '../message/useSuggestions.ts';
import { titleOf } from '../sessions/session-words.ts';
import { ContextRing } from './ContextRing.tsx';

const locale = navigator.language;
const words: Record<SendAction, string> = { send: copy.chatSend(locale), steer: copy.chatSteer(locale), queue: copy.chatQueue(locale), interrupt: copy.chatInterrupt(locale), stop: copy.chatStop(locale) };
type Props = Pick<OpenConversation, 'box' | 'conversation'> & { hosts: Hosts; host: Host; openUsage?(): void; openDictation(): void; /** What Esc does in place of what it does to the turn. */ escape?(): void; sessionId: string; sessions: ListedSession[]; preferences: PreferencesStore; aside: AsideMessages; dictation: Dictation; context?: { tokens: number; window?: number }; otherHost?: string; run(action: Promise<unknown>): void };

/** Where the next message of a session is written, with its agent and options. */
export function Composer({ hosts, host, openUsage, openDictation, box, conversation, sessionId, sessions, preferences, aside, dictation, context, otherHost, escape, run }: Props) {
  const { catalog, usage } = host;
  const written = useSyncExternalStore(box.subscribe, box.state);
  const { session } = useSyncExternalStore(conversation.subscribe, conversation.state);
  const { offers } = useSyncExternalStore(catalog.subscribe, catalog.state);
  const chosen = useSyncExternalStore(preferences.subscribe, preferences.state);
  const named = useNamedHosts(hosts, host.id, box);
  const suggestions = useSuggestions(box, { text: written.text, references: written.references, commands: box.commands(), offers, sessions, current: sessionId, folder: session?.folder, hosts: named.hosts });
  const activity = activityOf(session);
  useEffect(() => void usage.readUnlessRecent(), [usage, activity, offers]); // a turn that ended used some; with no offers yet there is no connection to ask
  const whileWorking = chosen['chat.whileWorking'];
  const action = box.action(whileWorking);
  const isEmpty = written.text.trim() === '' && written.files.length === 0;
  const options = box.options();
  const agent = written.agent ?? session?.agent;
  const send = () => void (isEmpty || named.send(() => run(box.submit(whileWorking))));
  const noteOf = (name: string) => {
    if (written.agent === undefined && session?.live !== false) return undefined;
    if (written.offered === undefined) return written.optionProblem ? undefined : copy.chatComposerReading(locale);
    return written.agent ? copy.chatComposerTakingOver(locale, { agent: name }) : copy.chatComposerNoneListed(locale, { agent: name });
  };
  return (
    <MessageFrame
      host={host.connection}
      box={box}
      written={written}
      label={written.quote ? copy.chatReplyPlaceholder(locale) : copy.chatComposerPlaceholder(locale)}
      otherHost={otherHost}
      chosen={chosen}
      suggestions={suggestions}
      send={send}
      escape={escape ?? (() => run(box.escape()))}
      drafts={{ aside, box, origin: titleOf(session ?? { title: null }) }}
      dictation={dictation}
      openDictation={openDictation}
      tools={<AgentMenu offers={offers} agent={agent} chooseAgent={box.chooseAgent} options={options} note={options.length === 0 && agent ? noteOf(agent) : undefined} chooseOption={(id, value) => run(box.chooseOption(id, value))} isBusy={['preparing', 'working', 'waiting'].includes(activity)} />}
      meter={chosen['chat.showsContextUsage'] && session && <ContextRing isLocal={runsOnLocalModel(options)} context={context} usage={usage} account={offers?.agents.find(({ name }) => name === session.agent)?.account ?? session.agent} otherHost={otherHost} openUsage={openUsage} />}
      actions={action === 'stop' ? (
            <InputGroupButton variant="default" size="icon-sm" aria-label={words.stop} title={words.stop} onClick={() => run(conversation.stopAll())}><SquareIcon className="fill-current" /></InputGroupButton>
          ) : (
            <SendButton label={words[action]} hasWords={action !== 'send'} help={named.isTrying ? copy.chatHostTrying(locale) : undefined} isSending={named.isTrying} disabled={isEmpty || named.isTrying} />
          )}
    />
  );
}
