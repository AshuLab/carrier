import type { SessionsReplies, SessionsRequest } from '../../../../src/client/connection/protocol.ts';
import { Disconnected } from '../../../../src/client/connection/service.ts';
import type { HostConnection } from '../../../../src/client/host/host.ts';
import { saver } from '../../../../src/client/base/saver.ts';
import { store } from '../../../../src/client/base/store.ts';

/** How often it is read again while it is on screen: the host does not say when it changes. */
export const USAGE_MS = 60_000;

type Usage = SessionsReplies['usage'];
type Request = Extract<SessionsRequest, { cmd: 'usage' }>;
export type UsageFilter = Pick<Request, 'days' | 'provider' | 'source' | 'search' | 'account'>;
export type UsageState = { filter: UsageFilter; value?: Usage; /** Of every account, whatever the filter is. */ quotas: Usage['quotas']; loading: boolean; problem?: Error };

export const isFiltering = ({ provider = 'all', source = 'all', search = '', account }: UsageFilter) => provider !== 'all' || source !== 'all' || search.trim() !== '' || account !== undefined;

/** What was used and what is left, of the days and the accounts that are asked for. */
export function usageStore(host: HostConnection) {
  const { state, set, subscribe } = store<UsageState>({ filter: { days: 30 }, quotas: [], loading: false });
  let turn = 0;
  let readAt = 0;
  let every: ReturnType<typeof setInterval> | undefined;
  let unfollow: (() => void) | undefined;

  /** `again` asks the accounts for their quotas now, instead of what the host keeps. */
  const load = async (again = false) => {
    const asked = ++turn;
    const { search, ...rest } = state().filter;
    const filter = { ...rest, ...(search?.trim() && { search: search.trim() }) };
    const narrowed = (filter.provider ?? 'all') !== 'all' || filter.account !== undefined; // its quotas are then only the ones of the filter
    const refresh = again && { refresh: true };
    set({ loading: true });
    readAt = Date.now();
    try {
      const all = narrowed ? (await host.ask('usage', { days: 7, ...refresh })).quotas : undefined;
      const value = await host.ask('usage', { ...filter, ...(narrowed ? {} : refresh) });
      if (asked === turn) set({ value, quotas: all ?? value.quotas, problem: undefined, loading: false });
    } catch (error) {
      if (asked !== turn) return;
      if (error instanceof Disconnected) readAt = 0; // the connection says it, and nothing was read
      set({ problem: error instanceof Disconnected ? undefined : (error as Error), loading: false });
    }
  };
  const changes = saver(() => void load());

  return {
    state,
    subscribe,
    changes,
    start: () => {
      if (unfollow !== undefined) return;
      unfollow = host.follow('offers', () => void load()); // the accounts are a part of it
      every = setInterval(() => void load(), USAGE_MS);
    },
    stop: () => {
      clearInterval(every);
      unfollow?.();
      unfollow = undefined;
    },
    filter: (filter: UsageFilter) => {
      set({ filter: { ...state().filter, ...filter } });
      return load();
    },
    /** Leaves one provider, or all when it was that one. */
    toggleProvider: (provider: NonNullable<UsageFilter['provider']>) => {
      set({ filter: { ...state().filter, provider: state().filter.provider === provider ? 'all' : provider } });
      return load();
    },
    /** Takes away every filter but the days. */
    clearFilters: () => {
      set({ filter: { days: state().filter.days } });
      return load();
    },
    checkAgain: () => load(true),
    /** For who only wants the quotas, as a message box: the host keeps them this long, and each reading goes through the history too. */
    readUnlessRecent: async () => void (Date.now() - readAt >= USAGE_MS && (await load())),
    /** Says what a model costs, that it is another one or that it is local. */
    override: (fields: Omit<Extract<SessionsRequest, { cmd: 'usageOverride' }>, 'id' | 'cmd'>) => changes.save(fields.model, () => host.ask('usageOverride', fields)),
  };
}
export type UsageStore = ReturnType<typeof usageStore>;
