import type { Losses } from '../sessions/actions.ts';
import type { SessionRow } from '../sessions/rows.ts';
import type { Hosts } from './hosts.ts';
import type { Navigation } from './navigation.ts';

/** Deletes these sessions, of any host, once the person agrees to what each host says is lost. How many were deleted; undefined when the person said no. Rejects, with nothing deleted, when a host cannot say it. */
export async function clearArchive(hosts: Pick<Hosts, 'find'>, where: Pick<Navigation, 'forget'>, rows: SessionRow[], confirm: (losses: Losses[]) => Promise<boolean>): Promise<number | undefined> {
  const byHost = [...Map.groupBy(rows, ({ hostId }) => hostId)].map(([hostId, mine]) => ({
    hostId,
    actions: hosts.find(hostId)!.sessionActions,
    sessions: mine.map(({ session }) => session),
  }));
  const losses = (await Promise.all(byHost.map(({ actions, sessions }) => actions.losses(sessions)))).filter((one) => one !== undefined);
  if (losses.length > 0 && (await confirm(losses)) === false) return undefined;
  const deleted = await Promise.all(
    byHost.map(async ({ hostId, actions, sessions }) => {
      const gone = await actions.remove(sessions.map(({ id }) => id));
      for (const sessionId of gone) where.forget(hostId, sessionId);
      return gone.length;
    }),
  );
  return deleted.reduce((all, some) => all + some, 0);
}
