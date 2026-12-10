import { expect, test } from 'vitest';
import { chatInstructions } from './instructions.ts';
import { agents } from './mcp/agents.ts';
import { capabilities } from './mcp/capabilities.ts';
import { delegateStart, delegateWait } from './mcp/delegate.ts';
import { history } from './mcp/history.ts';

test('every tool of the chat MCP is named, so a new one is not forgotten', () => {
  const text = chatInstructions({ mcp: true });
  for (const tool of [capabilities, history, agents, delegateStart, delegateWait]) expect(text).toContain(`\`${tool.name}\``);
});

test('a session is told of the tools only when it has them, and a delegated one nothing about delegating', () => {
  expect(chatInstructions({ mcp: false })).toContain('mermaid');
  expect(chatInstructions({ mcp: false })).not.toContain('carrier-chat');
  expect(chatInstructions({ mcp: true, child: true })).toContain('`history`');
  expect(chatInstructions({ mcp: true, child: true })).not.toContain('delegate_start');
});

test('a handoff goes after everything else', () => {
  expect(chatInstructions({ mcp: true, handoff: 'HANDOFF TEXT' }).endsWith('\n\nHANDOFF TEXT')).toBe(true);
});
