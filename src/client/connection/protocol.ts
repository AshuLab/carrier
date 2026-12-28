// The only file that reaches into Carrier's own source, and for types alone: nothing of Node ends up in the page, and a change of the protocol stops this from compiling.
export type { AudioNotice, AudioReplies, Heard } from '../../audio/replies.ts';
export type { AudioRequest } from '../../audio/requests.ts';
export type { ModelStatus } from '../../audio/models/model.ts';
export type { EngineReplies, EventsReply as ExecutionEvents, ExecEvent } from '../../control/replies.ts';
export type { EngineRequest } from '../../control/server.ts';
export type { MachineReplies, MachineReply } from '../../machine/answer.ts';
export type { HostRecord } from '../../machine/hosts.ts';
export type { MachineRequest } from '../../machine/requests.ts';
export type { Sharing } from '../../machine/sharing.ts';
export type { TextParams } from '../../orchestration/text-params.ts';
export type { EngineHello, Hello, Reply } from '../../protocol/messages.ts';
export type { ChangeNotice } from '../../sessions/changes.ts';
export type { EventsReply, SessionsReplies, TranscriptEvent } from '../../sessions/replies.ts';
export type { SessionsRequest } from '../../sessions/server.ts';
export type { WorkspaceInfo } from '../../sessions/workspace.ts';
export type { Reference } from '../../sessions/references.ts';
export type { ChatCommand, ChatOption } from '../../sessions/runner.ts';
export type { DraftReference, NewSessionDraftPlan } from '../../sessions/schema.ts';
export type { ListedProject } from '../../sessions/browse.ts';
export type { PlanRequest } from '../../sessions/plan.ts';
export type { SessionSummary } from '../../sessions/sessions.ts';

/** The protocol this page speaks; `satisfies` fails to compile when Carrier's number moves. */
export const protocolVersion = 3 satisfies typeof import('../../protocol/messages.ts').protocolVersion;

/** How `carrier web` closes a connection it cannot join, checked the same way. */
export const closeCodes = { badToken: 4401, unknownHost: 4404, needsToken: 4411, blocked: 4412, unreachable: 4502, noService: 4503 } as const satisfies typeof import('../../connection/web/server.ts').closeCodes;
