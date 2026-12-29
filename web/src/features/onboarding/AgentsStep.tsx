import { useState } from 'react';
import { AccountMark } from '@/components/AccountMark';
import { CopyLine } from '@/components/CopyLine';
import { RefreshCwIcon } from '@/components/icons';
import { Problem } from '@/components/Notice';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import { RadioGroup, RadioGroupItem } from '@/components/ui/radio-group';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { ToolRow } from '../../core/machine/checks.ts';
import { localAgents, type Agent, type Agents } from '../../core/onboarding/agents.ts';
import { commandOf, harnesses } from '../settings/providers/account-words.ts';
import { serverIcons, serverNames, serverWords } from '../settings/providers/ServerScreen.tsx';
import { OtherAgents } from './OtherAgents.tsx';
import { ToolLine } from './ToolLine.tsx';

const locale = navigator.language;
const iconOf = ({ harness }: Agent) => <AccountMark account={{ name: harness, harness }} className="size-4.5!" />;
type Props = { agents: Agents; git?: ToolRow; chosen?: string; problem?: string; choose(harness: string): void; look(): Promise<unknown> };

/** The agent new sessions start with, of the ones on this machine; what is missing has the line that puts it right. */
export function AgentsStep({ agents: { situation, ready, signedOut, others, servers }, git, chosen, problem, choose, look }: Props) {
  const [isLooking, setLooking] = useState(false);
  const again = () => {
    setLooking(true);
    void look().finally(() => setLooking(false));
  };
  return (
    <>
      {ready.length > 0 && (
        <RadioGroup aria-label={copy.onboardingAgentsTitle(locale, { which: 'choose' })} value={chosen ?? null} onValueChange={(harness) => choose(harness as string)}>
          <RowGroup title={copy.onboardingAgentsReady(locale)} className="max-h-96 overflow-y-auto *:shrink-0">
            {ready.map((agent) => <Row key={agent.harness} icon={iconOf(agent)} htmlFor={`agent-${agent.harness}`} title={harnesses[agent.harness].name} detail={agent.version}><RadioGroupItem id={`agent-${agent.harness}`} value={agent.harness} /></Row>)}
          </RowGroup>
        </RadioGroup>
      )}
      {problem && <Problem>{problem}</Problem>}
      {signedOut.length > 0 && (
        <RowGroup title={copy.onboardingAgentsSignIn(locale)}>
          {signedOut.map((agent) => <Row key={agent.harness} icon={iconOf(agent)} title={harnesses[agent.harness].name} detail={agent.version} below={<CopyLine label={harnesses[agent.harness].name} text={commandOf(agent.accounts[0]!, 'signIn')} />} />)}
        </RowGroup>
      )}
      {servers.length > 0 && (
        <RowGroup title={copy.onboardingLocalGroup(locale)}>
          {servers.map((server) => <Row key={server.kind} icon={serverIcons[server.kind]} title={serverNames[server.kind]} detail={copy.onboardingLocalDetail(locale, { agents: new Intl.ListFormat(locale).format(localAgents.map((one) => harnesses[one].name)) })}><span className="text-xs text-muted-foreground">{serverWords(server)}</span></Row>)}
        </RowGroup>
      )}
      {git && <RowGroup title={copy.onboardingGitGroup(locale)}><ToolLine row={git} /></RowGroup>}
      {others.length > 0 && <OtherAgents agents={others} isOnly={situation === 'install'} />}
      <Button type="button" variant="ghost" size="sm" className="self-end" disabled={isLooking} onClick={again}>{isLooking ? <Spinner /> : <RefreshCwIcon />}{copy.pieceCheckAgain(locale)}</Button>
    </>
  );
}
