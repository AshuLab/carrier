import { AccountMark } from '@/components/AccountMark';
import { chipLook } from '@/components/chip-look';
import { CommandIcon, MessageSquareIcon, ServerIcon, SparklesIcon } from '@/components/icons';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import type { ChatCommand, Reference } from '../../../../src/client/connection/protocol.ts';
import type { AgentAccount } from '../../core/host/accounts.ts';
import { sentPieces, type SentPiece } from '../../core/message/sent-pieces.ts';
import { looks } from './SuggestionMark.tsx';

export type Named = { commands: ChatCommand[]; references: Reference[]; accountOf(agent: string): AgentAccount; titleOf(sessionId: string): string | undefined; openSession(sessionId: string): void };
const none: Named = { commands: [], references: [], accountOf: (name) => ({ name, harness: name, label: name }), titleOf: () => undefined, openSession: () => {} };
const pill = 'h-5 align-[-0.3em] rounded-md px-1.5 text-xs';

/** The words of a sent message, with the commands, the sessions, the agents and the hosts it names as what they are. */
export function SentWords({ text, named = none }: { text: string; named?: Named }) {
  return sentPieces(text, named.commands, named.references).map((piece, at) => <Piece key={at} piece={piece} named={named} />);
}

function Piece({ piece, named: { accountOf, titleOf, openSession } }: { piece: SentPiece; named: Named }) {
  if ('text' in piece) return piece.text;
  if ('code' in piece) return <code className={`font-mono ${chipLook}`}>{piece.code}</code>;
  if ('command' in piece) return <Badge className={`${pill} font-mono ${looks[piece.command.kind]}`} title={piece.command.description}>{piece.command.kind === 'skill' ? <SparklesIcon /> : <CommandIcon />}/{piece.command.name}</Badge>;
  const { reference } = piece;
  if (reference.kind === 'agent') return <Badge className={`${pill} ${looks.agent}`} title={[reference.model, reference.effort].filter(Boolean).join(' · ')}><AccountMark account={accountOf(reference.agent)} className="size-3!" />{accountOf(reference.agent).label}</Badge>;
  if (reference.kind === 'host') return <Badge className={`${pill} ${looks.session}`}><ServerIcon className="size-3!" />{reference.name}</Badge>;
  return <Button variant="link" className="inline h-auto p-0 text-left text-[length:inherit] whitespace-normal underline" onClick={() => openSession(reference.sessionId)}><MessageSquareIcon className="mr-0.5 inline size-[1em]! align-[-0.12em]" />{titleOf(reference.sessionId) ?? reference.token.slice(1)}</Button>;
}
