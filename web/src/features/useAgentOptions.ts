import { useEffect, useState } from 'react';
import type { ChatOption } from '../../../src/client/connection/protocol.ts';
import type { HostConnection } from '../../../src/client/host/host.ts';

export type AgentModel = Pick<ChatOption['values'][number], 'id' | 'label' | 'efforts'>;
/** What it has before the agent says, which is not an agent that offers nothing. */
export const notRead: ChatOption[] = [];

/** What an agent offers a session: its models, its reasoning, its access. None until it says: asking starts it on the host. */
export function useAgentOptions(connection: HostConnection, agent: string | undefined): ChatOption[] {
  const [read, setRead] = useState<{ agent: string; options: ChatOption[] }>();
  useEffect(() => {
    if (!agent) return;
    let isMine = true;
    connection.ask('agentOptions', { agent }).then(({ options }) => void (isMine && setRead({ agent, options })), () => void (isMine && setRead({ agent, options: [] }))); // what is saved stays on screen
    return () => void (isMine = false);
  }, [connection, agent]);
  return read !== undefined && read.agent === agent ? read.options : notRead;
}
