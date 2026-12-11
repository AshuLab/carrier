// What Carrier tells every chat agent, on top of its harness's own system prompt (Claude Code's, Codex's developer instructions, agy's appended prompt).
//
// To tell the agents something new: write a section below and add it to the list in `chatInstructions`.
// Every session carries all of it, so a section says only what the agent cannot find out by itself, in a few lines.

const INTRO = 'You are running in Carrier, a chat app for coding agents.';

/** What the app draws (docs/macos/chat.md): a section here is a promise the app keeps. */
const DIAGRAMS = `## Diagrams
This chat draws Mermaid. When a diagram helps explain something, write it in a \`\`\`mermaid block instead of ASCII art.`;

/** When to reach for Carrier's own MCP (`mcp/`); what each tool takes is in its own description. */
const tools = (child: boolean) =>
  [
    '## Carrier tools',
    'The `carrier-chat` MCP server is Carrier\'s own. Ordinary coding tasks need none of it.',
    '- `capabilities`: this session (agent, model, folder) and whether git and gh are ready.',
    '- `history`: the stored messages of this session, or of a session it delegated to or was delegated by.',
    // a delegated session delegates no further
    ...(child ? [] : ['- `agents`, `delegate_start`, `delegate_wait`: hand a task to another agent and wait for its answer, when this session has them. Only when the person asks for other agents.', '- `delegate_list`, `delegate_cancel`: the agents this session handed a task to, and cutting one off.']),
  ].join('\n');

/** The instructions a conversation opens with. `handoff` is what a switched or forked session knows of the conversation before it, and goes last. */
export function chatInstructions({ mcp, child = false, handoff }: { mcp: boolean; child?: boolean; handoff?: string }): string {
  return [INTRO, DIAGRAMS, ...(mcp ? [tools(child)] : []), ...(handoff === undefined ? [] : [handoff])].join('\n\n');
}
