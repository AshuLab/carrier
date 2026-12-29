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

test('the instructions say what a wake is, and a delegated session is not told of it', () => {
  expect(chatInstructions({ mcp: true })).toContain('A wake is a message that says it was written by the agent of a session you created or of a provider run you started, not typed by the person');
  expect(chatInstructions({ mcp: true })).toContain('once for each provider run, unless you waited for it with `session_wait` or `provider_run_wait`');
  expect(chatInstructions({ mcp: true, child: true })).not.toContain('A wake');
});

test('an agent is told to wait for sessions with session_wait and runs with provider_run_wait, never with sleep, and session_create no longer says it is not told when one ends', () => {
  const text = chatInstructions({ mcp: true });
  expect(text).toContain('`session_wait`: wait for the sessions you reach, usually ones you created, never with `sleep`');
  expect(text).toContain('wait with `provider_run_wait`, never `sleep`');
  expect(chatInstructions({ mcp: true, child: true })).not.toContain('session_wait');
  const create = mcpTools.find((tool) => tool.name === 'session_create')!;
  expect(create.description).not.toContain('You are not told');
  expect(create.description).toContain('session_wait');
});

test('the instructions name project_list, the registered projects of the host', () => {
  expect(chatInstructions({ mcp: true })).toContain('`project_list`: the projects registered on this host');
});

test('the instructions say when to pass project, to find it with project_list, and to tell a refusal to the person', () => {
  const text = chatInstructions({ mcp: true });
  expect(text).toContain('`project` of `session_create` only when the person names a project');
  expect(text).toContain('or in a scratch folder of its own when this session is a scratch one');
  expect(text).toContain('find its name with `project_list`');
  for (const words of ['the project is not registered', 'two projects share its name', 'its folder is gone']) expect(text).toContain(words);
  expect(text).toContain('tell the person and do not work around it');
  expect(chatInstructions({ mcp: true, child: true })).not.toContain('`project`');
});

test('session_create opens in the named project, or as before when none is named, and no longer says in this repository', () => {
  const create = mcpTools.find((tool) => tool.name === 'session_create')!;
  expect(create.description).not.toContain('in this repository');
  expect(create.description).toContain('in the project project names or else in this session\'s repository');
  expect(create.description).toContain('the folder itself when it is not');
  expect(create.description).toContain('a scratch session has none, so it makes another scratch session with a folder of its own');
  const project = (create.input as any).shape.project.description as string;
  expect(project).toContain('or as another scratch session when this one is a scratch session');
});

test('the instructions tell the agent to check a whole request before it starts, to propose and wait, and never to change the host or the account', () => {
  const text = chatInstructions({ mcp: true });
  for (const words of ['`host_list`: this host and the other ones', 'check every part of it (host, account, model, project)', 'before you start the first', 'propose what could be done instead and wait', 'never change the host or the account by yourself']) expect(text).toContain(words);
  expect(chatInstructions({ mcp: true, child: true })).not.toContain('host_list');
});

test('the instructions name none of the old tools', () => {
  const old = ['delegate_start', 'delegate_wait', 'delegate_list', 'delegate_cancel', '`agents`', '`sessions`'];
  for (const text of [chatInstructions({ mcp: true }), chatInstructions({ mcp: true, child: true })]) for (const name of old) expect(text).not.toContain(name);
});

test('the person\'s own instructions go after Carrier\'s and before a handoff, and a delegated session is not given them', () => {
  const text = chatInstructions({ mcp: true, user: '  Answer in Spanish.  ', handoff: 'HANDOFF TEXT' });
  expect(text).toContain('## The person\'s instructions\nThey added this for every session on this host.\n\nAnswer in Spanish.\n\nHANDOFF TEXT');
  expect(text.indexOf('## Carrier tools')).toBeLessThan(text.indexOf('## The person'));
  expect(chatInstructions({ mcp: true, child: true, user: 'Answer in Spanish.' })).not.toContain('Spanish');
  expect(chatInstructions({ mcp: true, user: '  \n ' })).not.toContain('## The person');
});

test('a handoff goes after everything else', () => {
  expect(chatInstructions({ mcp: true, handoff: 'HANDOFF TEXT' }).endsWith('\n\nHANDOFF TEXT')).toBe(true);
});

test('the session of a call is told to speak, after what the person asks of every session, and not to draw', () => {
  const text = chatInstructions({ mcp: true, call: true, user: 'Always answer with a table.' });
  expect(text).toContain('`session_send`');
  expect(text).not.toContain('mermaid');
  expect(text).toContain('(Carrier, not the person)'); // how `tellCall` starts what it gives it
  expect(text.indexOf('This session is a voice call')).toBeGreaterThan(text.indexOf('Always answer with a table.'));
  expect(chatInstructions({ mcp: true })).not.toContain('voice call');
});

test('a session is told it can show HTML pages only when it has the tool: not a delegated one, nor a call', () => {
  expect(chatInstructions({ mcp: true })).toContain('show it with `html_show`');
  for (const without of [{ mcp: false }, { mcp: true, child: true }, { mcp: true, call: true }]) expect(chatInstructions(without)).not.toContain('html_show');
});

test('the instructions say how to create on another host, to say when work is not pushed, to ask before pushing and never push by itself, and to name the branch or pull request', () => {
  const text = chatInstructions({ mcp: true });
  for (const words of ['`session_create` with `host`', '`project_list` with that `host`', 'when the task is about work that is not pushed, say so before you start and ask whether to push it, never push by yourself', 'name the branch or pull request in the task', 'Its answer comes back by itself as a wake', 'never wait or poll for it']) expect(text).toContain(words);
  expect(chatInstructions({ mcp: true, child: true })).not.toContain('pushed');
  const create = mcpTools.find((tool) => tool.name === 'session_create')!;
  expect(create.description).toContain('From another host the answer comes back the same way');
  expect(create.description).toContain('never wait or poll for it');
  expect(mcpTools.find((tool) => tool.name === 'host_list')!.description).toContain('session_create takes one of them as host');
});
