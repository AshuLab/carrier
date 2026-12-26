// The only file that reaches into Carrier's own source, and for types alone: nothing of Node ends up in the page, and a change of the protocol stops this from compiling.
export type { AudioNotice, AudioReplies, Heard } from '../../../src/audio/replies.ts';
export type { AudioRequest } from '../../../src/audio/requests.ts';
export type { ModelStatus } from '../../../src/audio/models/model.ts';
export type { EngineReplies, EventsReply as ExecutionEvents, ExecEvent } from '../../../src/control/replies.ts';
export type { EngineRequest } from '../../../src/control/server.ts';
export type { MachineReplies, MachineReply } from '../../../src/machine/answer.ts';
export type { HostRecord } from '../../../src/machine/hosts.ts';
export type { MachineRequest } from '../../../src/machine/requests.ts';
export type { Sharing } from '../../../src/machine/sharing.ts';
export type { TextParams } from '../../../src/orchestration/text-params.ts';
export type { EngineHello, Hello, Reply } from '../../../src/protocol/messages.ts';
export type { ChangeNotice } from '../../../src/sessions/changes.ts';
export type { EventsReply, SessionsReplies, TranscriptEvent } from '../../../src/sessions/replies.ts';
export type { SessionsRequest } from '../../../src/sessions/server.ts';
export type { WorkspaceInfo } from '../../../src/sessions/workspace.ts';
export type { Reference } from '../../../src/sessions/references.ts';
export type { ChatCommand, ChatOption } from '../../../src/sessions/runner.ts';
export type { DraftReference, NewSessionDraftPlan } from '../../../src/sessions/schema.ts';
export type { ListedProject } from '../../../src/sessions/browse.ts';
export type { PlanRequest } from '../../../src/sessions/plan.ts';
export type { SessionSummary } from '../../../src/sessions/sessions.ts';

/** The protocol this page speaks; `satisfies` fails to compile when Carrier's number moves. */
export const protocolVersion = 3 satisfies typeof import('../../../src/protocol/messages.ts').protocolVersion;

/** How `carrier web` closes a connection it cannot join, checked the same way. */
export const closeCodes = { badToken: 4401, unknownHost: 4404, needsToken: 4411, blocked: 4412, unreachable: 4502, noService: 4503 } as const satisfies typeof import('../../../src/connection/web/server.ts').closeCodes;
