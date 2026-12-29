import type { createUsage } from '../usage/service.ts';
import type { createAllowedHosts } from './allowed-hosts.ts';
import type { AttachmentConnection } from './attachment-uploads.ts';
import type { getProjectIconImage, hostInfo, listDirectory, listProjects } from './browse.ts';
import type { SubscribeReply } from './changes.ts';
import type { editSessionsSettings, getSessionsSettings } from './config.ts';
import type { createDisk } from './disk.ts';
import type { engineRequests } from './engine-requests.ts';
import type { StepEvent } from './plan.ts';
import type { projectEdits } from './project-edits.ts';
import type { createProjects } from './projects.ts';
import type { providersRequests } from './providers-requests.ts';
import type { ChatEvent } from './runner.ts';
import type { SessionsRequest } from './server.ts';
import type { LiveSessions } from './sessions.ts';
import type { skillRequests } from './skill-requests.ts';

// What the sessions service answers to each request, for a client in TypeScript: taken from the code that answers, so a reply that changes stops the client from compiling.
// A request with no entry here, or whose code says only `unknown`, stops this file from compiling (`Untyped`).

/** An event as it is kept: the ones that are only streamed or are the host's own are never stored, and an option says which one in `option`, since `id` is the event's. */
type Stored<Event> = Event extends { kind: 'delta' | 'turn_start' | 'title' | 'background' } ? never : Event extends { kind: 'option' } ? { kind: 'option'; option: string; value: string } : Event;
/** One event of a transcript as `events` answers it. */
export type TranscriptEvent = { id: number; at: number; forkable?: true } & Stored<ChatEvent | StepEvent>;

export type EventsReply = Omit<ReturnType<LiveSessions['events']>, 'events'> & { events: TranscriptEvent[] };

/** The parts `startSessionsHost` gathers to answer, in the same order. */
type Controls = Omit<LiveSessions, 'events' | 'open' | 'openPlan'> &
  ReturnType<typeof createUsage> &
  ReturnType<typeof createAllowedHosts>['requests'] &
  Pick<ReturnType<typeof createDisk>, 'listProjectDisk'> &
  Omit<ReturnType<typeof createProjects>, 'stop'> &
  ReturnType<typeof providersRequests> &
  ReturnType<typeof engineRequests> &
  ReturnType<typeof skillRequests> &
  typeof projectEdits & {
    /** Of the form with a plan; the one with a folder also says the options. */
    open: LiveSessions['openPlan'];
    events(): EventsReply;
    subscribe(): SubscribeReply;
    hostInfo: typeof hostInfo;
    listProjects: typeof listProjects;
    listDirectory: typeof listDirectory;
    getProjectIconImage: typeof getProjectIconImage;
    getSessionsSettings: typeof getSessionsSettings;
    editSessionsSettings: typeof editSessionsSettings;
    beginAttachment: AttachmentConnection['begin'];
    putAttachmentChunk: AttachmentConnection['put'];
    finishAttachment: AttachmentConnection['finish'];
    discardAttachment: AttachmentConnection['discard'];
    stop(): undefined;
  };

export type SessionsCommand = SessionsRequest['cmd'];
export type SessionsReplies = { [Command in SessionsCommand]: Command extends keyof Controls ? Awaited<ReturnType<Controls[Command]>> : unknown };

type Untyped = { [Command in SessionsCommand]: unknown extends SessionsReplies[Command] ? Command : never }[SessionsCommand];
null satisfies [Untyped] extends [never] ? null : Untyped;
