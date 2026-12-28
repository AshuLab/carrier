import { expect, test } from 'vitest';
import type { ChatCommand, Reference } from '../../../../src/client/connection/protocol.ts';
import { sentPieces } from './sent-pieces.ts';

const clear = { id: '1', name: 'clear', kind: 'command', description: '' } as ChatCommand;
const agent: Reference = { kind: 'agent', token: '@codex', agent: 'codex' };
const session: Reference = { kind: 'session', token: '@codex (a1b2)', sessionId: 'a1b2' };

test('a message shows the commands, sessions and agents it names, and nothing that only looks like one', () => {
  expect(sentPieces('/clear', [clear], [])).toEqual([{ command: clear }]);
  expect(sentPieces('first /clear now', [clear], [])).toEqual([{ text: 'first ' }, { command: clear }, { text: ' now' }]);
  expect(sentPieces('/clearly and a/clear and `/clear`', [clear], [])).toEqual([{ text: '/clearly and a/clear and ' }, { code: '/clear' }]);
  expect(sentPieces('@codex look, then @codex (a1b2).', [], [agent, session])).toEqual([{ reference: agent }, { text: ' look, then ' }, { reference: session }, { text: '.' }]);
  expect(sentPieces('@codexes', [], [agent])).toEqual([{ text: '@codexes' }]);
});
