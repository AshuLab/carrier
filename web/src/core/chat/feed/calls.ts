import type { TranscriptEvent } from '../../../../../src/client/connection/protocol.ts';
import type { Call, Of, Subagent, ToolKind } from './rows.ts';

// The calls of tools, of the agent and of its subagents.

/** One field of a JSON text that can be cut: what there is of it. */
export function field(name: string, json: string): string | undefined {
  const raw = new RegExp(`"${name}"\\s*:\\s*"((?:[^"\\\\]|\\\\[^])*)`).exec(json)?.[1];
  if (raw === undefined) return undefined;
  try {
    return JSON.parse(`"${raw}"`) as string;
  } catch {
    return raw;
  }
}

const kinds: Record<Exclude<ToolKind, 'mcp' | 'other'>, string[]> = {
  read: ['Read', 'read_file', 'view_file'],
  search: ['Grep', 'Glob', 'grep_search', 'find_by_name'],
  edit: ['Edit', 'MultiEdit', 'Write', 'NotebookEdit', 'apply_patch', 'edit_file', 'write_file', 'write_to_file', 'replace_file_content', 'multi_replace_file_content'],
  shell: ['Bash', 'shell', 'exec_command', 'command', 'run_command'],
};
const kindOfTool = new Map(Object.entries(kinds).flatMap(([kind, tools]) => tools.map((tool) => [tool, kind as ToolKind])));
export const toolKind = (tool: string): ToolKind => (/^mcp__.+?__./.test(tool) ? 'mcp' : (kindOfTool.get(tool) ?? 'other'));

export const callOf = (event: Of<'tool_start' | 'tool_end'>): Call => ({ id: event.callId, tool: event.tool, kind: toolKind(event.tool), arg: event.arg ?? '', status: 'running', startedAt: event.at, output: [] });
export function finish(call: Call, end: Of<'tool_start' | 'tool_end'>): void {
  const output = end.output ?? [];
  Object.assign(call, { status: end.status === 'err' ? 'failed' : 'ok', endedAt: end.at, output: output.slice(0, output.findLastIndex((line) => line !== '') + 1) });
}
export const stopCalls = (calls: Call[]) => {
  for (const call of calls) if (call.status === 'running') call.status = 'stopped';
};

export const subagentOf = (event: Of<'task'>): Subagent => ({ id: event.callId, taskId: event.taskId, title: '', status: 'running', steps: 0, calls: [], thoughts: [], startedAt: event.at });
export function applyTask(subagent: Subagent, event: Of<'task'>): void {
  subagent.type = event.agentType ?? subagent.type;
  subagent.steps = Math.max(subagent.steps, event.tools ?? 0);
  if (event.state === 'started') subagent.title = event.text || subagent.title;
  else if (event.state === 'progress') {
    if (subagent.calls.length === 0 && event.lastTool !== undefined) subagent.step = { tool: event.lastTool };
  } else {
    Object.assign(subagent, { status: event.state, endedAt: event.at, report: event.state === 'stopped' ? undefined : event.summary?.trim() || subagent.report });
    stopCalls(subagent.calls);
  }
}
export function applyInside(subagent: Subagent, event: TranscriptEvent): void {
  if (event.kind === 'tool_start') {
    const call = callOf(event);
    subagent.calls.push(call);
    subagent.steps = Math.max(subagent.steps, subagent.calls.length);
    subagent.step = { call };
  } else if (event.kind === 'tool_end') {
    const call = subagent.calls.find(({ id }) => id === event.callId);
    if (call !== undefined) finish(call, event);
  } else if (event.kind === 'reasoning') {
    subagent.step = 'thinking';
    if (event.text.trim() !== '') subagent.thoughts.push({ id: `e${event.id}`, text: event.text.trim(), at: event.at, before: subagent.calls.length });
  } else if (event.kind === 'assistant') subagent.step = 'answering';
}
