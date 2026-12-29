import type { TranscriptEvent } from '../../../../../src/client/connection/protocol.ts';

// A transcript as the rows a chat shows, the same as the apps' (`apple/Sources/CarrierCore/Chat/ChatFeed.swift`). Rows say what happened, never words: those are the page's.

/** An event of one kind. */
export type Of<Kind extends TranscriptEvent['kind']> = Extract<TranscriptEvent, { kind: Kind }>;
type Ended = 'completed' | 'failed' | 'stopped';

export type ToolKind = 'read' | 'search' | 'edit' | 'shell' | 'mcp' | 'other';
export type Call = {
  id: string;
  tool: string;
  kind: ToolKind;
  arg: string;
  status: 'running' | 'ok' | 'failed' | 'stopped';
  startedAt: number;
  endedAt?: number;
  output: string[];
};
/** `before` is how many calls of the group came before it. */
export type Thought = { id: string; text: string; at: number; before: number };
export type Subagent = {
  id: string;
  taskId: string;
  type?: string;
  title: string;
  status: 'running' | Ended;
  /** What it does now: a tool by name when that is all the provider says. */
  step?: { tool: string } | { call: Call } | 'thinking' | 'answering';
  steps: number;
  calls: Call[];
  thoughts: Thought[];
  startedAt: number;
  endedAt?: number;
  /** What it returned, or why it failed. */
  report?: string;
};
export type TurnSummary = Partial<Record<'input' | 'cacheRead' | 'cacheWrite' | 'output' | 'context' | 'window', number>> & { model?: string; ms?: number };
export type HandedOver = { made: 'session' | 'run'; agent?: string; model?: string; effort?: string; project?: string; task?: string; /** The session or the run, once it is made; none for one on another host, which this page does not open. */ to?: string; host?: string; problem?: string; status: Call['status'] };
/** Whether the agent took what came back: it has not yet, waits for it, read it, never did, or the person sent it. */
export type Reading = 'pending' | 'waiting' | 'read' | 'unread' | 'sent';

export type FeedRow = { id: string } & (
  | { row: 'user'; event: Of<'user'> }
  | { row: 'agent'; text: string; writing: boolean; /** The end of its turn, when the session can be forked there. */ forkAt?: number }
  | { row: 'tools'; calls: Call[]; thoughts: Thought[]; subagents: Subagent[]; since?: number; erred: boolean }
  | { row: 'approval'; event: Of<'approval'>; /** `gone` ended with no answer. */ state: 'waiting' | 'answered' | 'gone'; choiceId?: string; answers?: Record<string, string> }
  | { row: 'turnEnd'; summary: TurnSummary }
  | { row: 'stopped' }
  | { row: 'error'; event: Of<'error'> }
  | { row: 'compacted'; event: Of<'compact'> }
  | { row: 'cleared'; freed?: number }
  | { row: 'notice'; event: Of<'notice'> }
  | ({ row: 'handedOver' } & HandedOver)
  | { row: 'page'; page: string; title: string }
  | { row: 'handedBack'; event: Of<'handback'>; reading?: Reading }
);
/** A row of one kind. */
export type Row<Name extends FeedRow['row']> = Extract<FeedRow, { row: Name }>;
