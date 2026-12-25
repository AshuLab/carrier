import type { AttachmentConnection } from './attachment-uploads.ts';
import type { hostInfo, listDirectory, listProjects } from './browse.ts';
import type { SubscribeReply } from './changes.ts';
import type { getSessionsSettings } from './config.ts';
import type { StepEvent } from './plan.ts';
import type { createProjects } from './projects.ts';
import type { ChatEvent } from './runner.ts';
import type { LiveSessions } from './sessions.ts';

// What the sessions service answers to each request, for a client in TypeScript: taken from the code that answers, so a reply that changes stops the client from compiling.
// A request is added here when a client first uses it.

/** An event as it is kept: the ones that are only streamed or are the host's own are never stored, and an option says which one in `option`, since `id` is the event's. */
type Stored<Event> = Event extends { kind: 'delta' | 'turn_start' | 'title' | 'background' } ? never : Event extends { kind: 'option' } ? { kind: 'option'; option: string; value: string } : Event;
/** One event of a transcript as `events` answers it. */
export type TranscriptEvent = { id: number; at: number; forkable?: true } & Stored<ChatEvent | StepEvent>;

type Answered =
  | 'list' | 'resume' | 'send' | 'answer' | 'interrupt' | 'stopTask' | 'setOption' | 'retryPreparation' | 'cancelPreparation' | 'offers' | 'agentOptions'
  | 'workspace' | 'fetch' | 'suggestName' | 'checkName' | 'saveNewDraft' | 'deleteNewDraft';
type Projects = ReturnType<typeof createProjects>;
export type EventsReply = Omit<ReturnType<LiveSessions['events']>, 'events'> & { events: TranscriptEvent[] };
export type SessionsReplies = { [Command in Answered]: Awaited<ReturnType<LiveSessions[Command]>> } & {
  subscribe: SubscribeReply;
  events: EventsReply;
  /** Of the form with a plan; the one with a folder also says the options. */
  open: Awaited<ReturnType<LiveSessions['openPlan']>>;
  hostInfo: ReturnType<typeof hostInfo>;
  listProjects: Awaited<ReturnType<typeof listProjects>>;
  listDirectory: Awaited<ReturnType<typeof listDirectory>>;
  getSessionsSettings: ReturnType<typeof getSessionsSettings>;
  githubRepos: Awaited<ReturnType<Projects['githubRepos']>>;
  repoBranches: Awaited<ReturnType<Projects['repoBranches']>>;
  beginAttachment: ReturnType<AttachmentConnection['begin']>;
  putAttachmentChunk: ReturnType<AttachmentConnection['put']>;
  finishAttachment: ReturnType<AttachmentConnection['finish']>;
  discardAttachment: ReturnType<AttachmentConnection['discard']>;
};
