import { ArrowUpIcon, FileClockIcon } from 'lucide-react';
import { useEffect, useSyncExternalStore } from 'react';
import { Alert, AlertAction, AlertDescription } from '@/components/ui/alert';
import { Button } from '@/components/ui/button';
import { InputGroupButton } from '@/components/ui/input-group';
import { Spinner } from '@/components/ui/spinner';
import { toast } from '@/components/ui/toast';
import type { Host } from '../../core/app/hosts.ts';
import type { Navigation } from '../../core/app/navigation.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import type { AsideMessages } from '../../core/message/aside.ts';
import { canSend, written } from '../../core/new-session/state.ts';
import type { PreferencesStore } from '../../core/preferences/preferences.ts';
import { AgentOptions } from '../message/AgentOptions.tsx';
import { AsideList } from '../message/AsideList.tsx';
import { MessageFrame } from '../message/MessageFrame.tsx';
import { useSuggestions } from '../message/useSuggestions.ts';
import { PageHeader } from '../shell/PageHeader.tsx';
import { BranchChoice } from './BranchChoice.tsx';
import { PlaceDialog } from './PlaceDialog.tsx';

const locale = navigator.language;
type Props = { host: Host; otherHost?: string; where: Navigation; preferences: PreferencesStore; aside: AsideMessages; sent(session: { sessionId: string; message: string; typedSince: string }): void };

/** Where a session begins: the place it works in, its agent and its first message. */
export function NewSessionPage({ host, otherHost, where, preferences, aside, sent }: Props) {
  const { catalog, newSession: store, sessions } = host;
  const state = useSyncExternalStore(store.subscribe, store.state);
  const has = useSyncExternalStore(catalog.subscribe, catalog.state);
  const chosen = useSyncExternalStore(preferences.subscribe, preferences.state);
  const { sessions: listed } = useSyncExternalStore(sessions.subscribe, sessions.state);
  useEffect(() => void catalog.refresh(), [catalog]); // the settings may have changed since
  const suggestions = useSuggestions(store, { text: state.text, references: state.references, commands: state.offered.commands, offers: has.offers, sessions: listed });
  const isWritten = written(state);
  const problems = [has.offersRefused, state.placeProblem, state.fetchProblem, state.optionsProblem, state.problem].filter((one) => one !== undefined);
  const send = () => void store.send().then((session) => session && sent(session));
  return (
    <>
      <PageHeader where={where} title={copy.sessionsNew(locale)} subtitle={otherHost} />
      <div className="flex min-h-0 flex-1 flex-col overflow-y-auto p-6">
        <div className="m-auto flex w-full max-w-3xl flex-col gap-4">
          <h2 className="text-2xl font-semibold">{copy.newSessionTitle(locale)}</h2>
          <div className="flex flex-wrap items-center gap-2"><PlaceDialog host={host} /><BranchChoice store={store} has={has} /></div>
          {problems.map((problem) => (
            <Alert key={problem.message} variant="destructive">
              <AlertDescription>{problem.message}</AlertDescription>
              {problem === state.placeProblem && <AlertAction><Button variant="outline" size="xs" onClick={() => void store.retryPlace()}>{copy.epicsTryAgain(locale)}</Button></AlertAction>}
            </Alert>
          ))}
          <MessageFrame
            box={store}
            written={state}
            label={copy.newSessionPlaceholderWrite(locale)}
            otherHost={otherHost}
            chosen={chosen}
            suggestions={suggestions}
            send={send}
            tools={
              <>
                <AsideList aside={aside} box={store} empty={isWritten === false} origin={copy.sessionsNew(locale)} />
                <AgentOptions offers={has.offers} agent={state.agent} chooseAgent={store.chooseAgent} options={store.options()} chooseOption={store.chooseOption} />
                {state.loadingOptions && <Spinner aria-label={copy.newSessionReadingOptions(locale)} />}
              </>
            }
            actions={
              <>
                {isWritten && <InputGroupButton size="icon-sm" aria-label="Save for later" title="Save for later" onClick={() => void store.leave().catch((error: Error) => toast.add({ type: 'error', title: error.message }))}><FileClockIcon /></InputGroupButton>}
                <InputGroupButton type="submit" variant="default" size="icon-sm" aria-label={copy.newSessionSend(locale)} title={copy.newSessionSend(locale)} disabled={canSend(state, has) === false}>{state.sending ? <Spinner /> : <ArrowUpIcon />}</InputGroupButton>
              </>
            }
          />
        </div>
      </div>
    </>
  );
}
