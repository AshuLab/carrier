import { useEffect, useSyncExternalStore } from 'react';
import type { Host, Hosts } from '../../core/app/hosts.ts';
import type { Navigation } from '../../core/app/navigation.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { runsOnLocalModel } from '../../core/message/agent-menu.ts';
import type { Dictation } from '../../core/dictation/dictation.ts';
import type { AsideMessages } from '../../core/message/aside.ts';
import { sendSteps } from '../../core/new-session/send-steps.ts';
import { canSend } from '../../core/new-session/state.ts';
import type { PreferencesStore } from '../../../../src/client/preferences/preferences.ts';
import { ContextRing } from '../chat/ContextRing.tsx';
import { AgentMenu } from '../message/AgentMenu.tsx';
import { MessageFrame } from '../message/MessageFrame.tsx';
import { SendButton } from '../message/SendButton.tsx';
import { useNamedHosts } from '../message/useNamedHosts.ts';
import { useSuggestions } from '../message/useSuggestions.ts';
import { PageHeader } from '../shell/PageHeader.tsx';
import { BranchChoice } from './BranchChoice.tsx';
import { HostChoice } from './HostChoice.tsx';
import { PlaceDialog } from './PlaceDialog.tsx';
import { PlaceNotices } from './PlaceNotices.tsx';
import { SendSteps } from './SendSteps.tsx';

const locale = navigator.language;
type Props = { hosts: Hosts; host: Host; otherHost?: string; where: Navigation; preferences: PreferencesStore; aside: AsideMessages; dictation: Dictation; sent(session: { sessionId: string; message: string; typedSince: string }): void };

/** Where a session begins: the place it works in, its agent and its first message. */
export function NewSessionPage({ hosts, host, otherHost, where, preferences, aside, dictation, sent }: Props) {
  const { catalog, newSession: store, sessions, usage } = host;
  const state = useSyncExternalStore(store.subscribe, store.state);
  const has = useSyncExternalStore(catalog.subscribe, catalog.state);
  const chosen = useSyncExternalStore(preferences.subscribe, preferences.state);
  const { sessions: listed } = useSyncExternalStore(sessions.subscribe, sessions.state);
  useEffect(() => void catalog.refresh(), [catalog]); // the settings may have changed since
  useEffect(() => void usage.readUnlessRecent(), [usage, has.offers]); // with no offers yet there is no connection to ask
  useEffect(() => store.show(), [store]);
  const named = useNamedHosts(hosts, host.id, store);
  const suggestions = useSuggestions(store, { text: state.text, references: state.references, commands: state.offered.commands, offers: has.offers, sessions: listed, hosts: named.hosts });
  const { place } = state;
  const note = place?.kind === 'project' ? copy.newSessionProjectNote(locale, { folder: place.folder }) : place?.kind === 'scratch' ? copy.newSessionScratchNote(locale) : undefined;
  const isReady = canSend(state, has) && named.isTrying === false;
  const send = () => void (isReady && named.send(() => void store.send().then((session) => session && sent(session))));
  return (
    <>
      <PageHeader where={where} title={copy.sessionsNew(locale)} subtitle={otherHost} />
      <div className="flex min-h-0 flex-1 flex-col overflow-y-auto p-6">
        <div className="m-auto flex w-full max-w-[51.25rem] flex-col gap-4">
          <div className="mb-4 text-center"><h2 className="text-3xl font-semibold tracking-tight text-balance">{copy.newSessionTitle(locale)}</h2><p className="mt-1 text-lg text-balance text-muted-foreground">{copy.newSessionSubtitle(locale)}</p></div>
          <div className="flex flex-wrap items-center gap-2 text-sm text-muted-foreground"><HostChoice {...{ hosts, host, where }} />{copy.newSessionWorkIn(locale)}<PlaceDialog host={host} otherHost={otherHost} /><BranchChoice store={store} has={has} /></div>
          <MessageFrame
            host={host.connection}
            box={store}
            written={state}
            label={place === undefined ? copy.newSessionPlaceholderNone(locale) : copy.newSessionPlaceholderWrite(locale)}
            otherHost={otherHost}
            chosen={chosen}
            suggestions={suggestions}
            send={send}
            drafts={{ aside, box: store, origin: copy.sessionsNew(locale) }}
            dictation={dictation}
            openDictation={() => where.settings.show('dictation')}
            tools={<AgentMenu offers={has.offers} agent={state.agent} chooseAgent={store.chooseAgent} options={store.options()} chooseOption={store.chooseOption} note={state.loadingOptions ? copy.newSessionReadingOptions(locale) : (state.optionsProblem?.message ?? copy.newSessionEmptyOptions(locale))} />}
            meter={chosen['chat.showsContextUsage'] && state.agent && <ContextRing isNew isLocal={runsOnLocalModel(store.options())} usage={usage} account={has.offers?.agents.find(({ name }) => name === state.agent)?.account ?? state.agent} otherHost={otherHost} openUsage={otherHost === undefined ? () => where.show('usage') : undefined} />}
            actions={<SendButton label={copy.newSessionSend(locale)} help={named.isTrying ? copy.chatHostTrying(locale) : isReady ? undefined : copy.newSessionSendHelp(locale)} isSending={state.sending || named.isTrying} disabled={isReady === false} />}
          />
          <PlaceNotices store={store} state={state} has={has} />
          <SendSteps steps={sendSteps(state, has)} note={note} />
        </div>
      </div>
    </>
  );
}
