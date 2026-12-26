import type { EngineReplies } from '../../../connection/protocol.ts';
import type { FleetConfig } from '../../settings/roles.ts';

type Session = EngineReplies['sessions']['sessions'][number];
export type EpicSession = {
  session: Session;
  state: 'running' | 'done' | 'stopped';
  /** The bot it acted as; absent for a person's own login and when it is not known. */
  bot?: string;
  effort?: string;
  /** Only the last one, until the person opens or folds them. */
  startsOpen: boolean;
};
/** The executions of an epic, the oldest first as in a chat (Fleet says the newest first), each with who it acted as by Fleet's settings of now. */
export function epicSessions({ sessions }: EngineReplies['sessions'], config?: FleetConfig): EpicSession[] {
  return sessions.toReversed().map((session, at): EpicSession => {
    const role = config?.agents[session.role];
    const key = session.profile ?? role?.profile;
    const profile = key === undefined ? undefined : config?.profiles[key];
    const state = session.status === 'running' ? 'running' : session.status === 'finished' ? 'done' : 'stopped';
    const isUnknown = session.profile !== null && profile === undefined; // a profile the settings no longer have still has its name
    return {
      session,
      state,
      bot: profile?.kind === 'forge' ? profile.agent : isUnknown ? (session.profile ?? undefined) : undefined,
      effort: role?.model === session.agent.model ? role.effort : undefined,
      startsOpen: at === sessions.length - 1,
    };
  });
}
