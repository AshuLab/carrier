import type { ListedProject, SessionsReplies } from '../../connection/protocol.ts';
import { Refused } from '../../connection/service.ts';
import type { HostConnection } from './host.ts';
import { oneAtATime, store } from '../base/store.ts';

export type CatalogState = {
  /** The agents and accounts of the host, and whether it has scratch sessions; absent until it answers. */
  offers?: SessionsReplies['offers'];
  /** What a new session starts from. */
  settings?: SessionsReplies['getSessionsSettings']['settings'];
  /** The host's home and the folder where it clones and makes projects. */
  info?: SessionsReplies['hostInfo'];
  projects: ListedProject[];
  offersRefused?: Refused;
  projectsRefused?: Refused;
};

/** What a host has to start a session with. Each part is read again when the host says that it changed, and one that is refused leaves the others. */
export function catalogStore(host: HostConnection) {
  const { state, set, subscribe } = store<CatalogState>({ projects: [] });
  let unfollow: (() => void)[] = [];
  const refusal = (error: unknown) => (error instanceof Refused ? error : undefined);

  const readOffers = oneAtATime(async () => {
    try {
      const [offers, { settings }, info] = await Promise.all([host.ask('offers', {}), host.ask('getSessionsSettings', {}), host.ask('hostInfo', {})]);
      set({ offers, settings, info, offersRefused: undefined });
    } catch (error) {
      set({ offersRefused: refusal(error) });
    }
  });
  const readProjects = oneAtATime(async () => {
    try {
      const { projects } = await host.ask('listProjects', {});
      set({ projects, projectsRefused: undefined });
    } catch (error) {
      set({ projectsRefused: refusal(error) });
    }
  });

  return {
    state,
    subscribe,
    start: () => {
      if (unfollow.length === 0) unfollow = [host.follow('offers', readOffers), host.follow('projects', readProjects)];
    },
    stop: () => {
      for (const leave of unfollow) leave();
      unfollow = [];
    },
    /** Reads the settings again: the host does not say when they change. */
    refresh: readOffers,
  };
}
export type Catalog = ReturnType<typeof catalogStore>;
