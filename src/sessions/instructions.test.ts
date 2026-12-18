import { expect, test } from 'vitest';
import { chatInstructions } from './instructions.ts';
import { mcpTools } from './mcp/tools.ts';

test('every tool of the sessions MCP is named, so a new one is not forgotten', () => {
  const text = chatInstructions({ mcp: true });
  for (const tool of mcpTools) expect(text).toContain(`\`${tool.name}\``);
});

test('a session is told of the tools only when it has them, and a delegated one nothing about delegating', () => {
  expect(chatInstructions({ mcp: false })).toContain('mermaid');
  expect(chatInstructions({ mcp: false })).not.toContain('carrier-sessions');
  expect(chatInstructions({ mcp: true, child: true })).toContain('`session_read`');
  expect(chatInstructions({ mcp: true, child: true })).not.toContain('provider_run_start');
  expect(chatInstructions({ mcp: true, child: true })).toContain('start no subagents');
  expect(chatInstructions({ mcp: true })).toContain('`provider_run_wait`, never `sleep`');
});

test('the instructions name none of the old tools', () => {
  const old = ['delegate_start', 'delegate_wait', 'delegate_list', 'delegate_cancel', '`agents`', '`sessions`'];
  for (const text of [chatInstructions({ mcp: true }), chatInstructions({ mcp: true, child: true })]) for (const name of old) expect(text).not.toContain(name);
});

test('a handoff goes after everything else', () => {
  expect(chatInstructions({ mcp: true, handoff: 'HANDOFF TEXT' }).endsWith('\n\nHANDOFF TEXT')).toBe(true);
});
