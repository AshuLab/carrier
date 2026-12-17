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
    'The `carrier-sessions` MCP server is Carrier\'s own. Ordinary coding tasks need none of it.',
    '- `capabilities`: this session (agent, model, folder).',
    '- `session_read`: the stored messages of this session, of one it delegated to or was delegated by, or of one the person named, from the start, from the end or from a time.',
    ...(child ? [] : ['- `sessions`, `session_create`, `session_send`, `session_stop`: the person\'s other sessions. You reach only the ones the person named (a message says `the session "…" (id …)`) and the ones you create. Only when the person asks.']),
    // a delegated session delegates no further
    ...(child
      ? ['- You were handed a task: do it yourself and start no subagents.']
      : [
          '- `agents`, `delegate_start`, `delegate_wait`: hand a task to another agent and wait for its answer, when this session has them. Only when the person asks for other agents.',
          '- `delegate_list`, `delegate_cancel`: the agents this session handed a task to, and cutting one off.',
          '- A message that says `the agent "…" (model …, effort …)` is the person choosing who does that work: delegate to it, or create the session on it, with that model and effort.',
          // a native subagent of the session's own agent is not a delegation, and a wait loop in the shell burns turns `delegate_wait` spends for free
          '- A helper of your own agent is your native subagent, not `delegate_start`. While a child works, wait with `delegate_wait`, never `sleep`, a loop or a poll of its session. A child takes no second message: a new check or review is a new `delegate_start`.',
          '- When the agent the person named is not in `agents`, say so. Never do its part yourself or hand it to another agent unasked.',
        ]),
  ].join('\n');

/** The instructions a conversation opens with. `handoff` is what a switched or forked session knows of the conversation before it, and goes last. */
export function chatInstructions({ mcp, child = false, handoff }: { mcp: boolean; child?: boolean; handoff?: string }): string {
  return [INTRO, DIAGRAMS, ...(mcp ? [tools(child)] : []), ...(handoff === undefined ? [] : [handoff])].join('\n\n');
}
