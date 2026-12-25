import type { SessionsReplies, SessionsRequest } from '../../connection/protocol.ts';
import type { HostConnection } from '../host/host.ts';
import { saver } from '../base/saver.ts';
import { store } from '../base/store.ts';

/** How often it is read again while it is on screen: the host does not say when it changes. */
export const USAGE_MS = 60_000;

type Usage = SessionsReplies['usage'];
type Request = Extract<SessionsRequest, { cmd: 'usage' }>;
export type UsageFilter = Pick<Request, 'days' | 'provider' | 'source' | 'search' | 'account'>;
export type UsageState = { filter: UsageFilter; value?: Usage; /** Of every account, whatever the filter is. */ quotas: Usage['quotas']; loading: boolean; problem?: Error };

/** What was used and what is left, of the days and the accounts that are asked for. */
export function usageStore(host: HostConnection) {
  const { state, set, subscribe } = store<UsageState>({ filter: { days: 30 }, quotas: [], loading: false });
  let turn = 0;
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
    try {
      const all = narrowed ? (await host.ask('usage', { days: 7, ...refresh })).quotas : undefined;
      const value = await host.ask('usage', { ...filter, ...(narrowed ? {} : refresh) });
      if (asked === turn) set({ value, quotas: all ?? value.quotas, problem: undefined, loading: false });
    } catch (error) {
      if (asked === turn) set({ problem: error as Error, loading: false });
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
    checkAgain: () => load(true),
    /** Says what a model costs, that it is another one or that it is local. */
    override: (fields: Omit<Extract<SessionsRequest, { cmd: 'usageOverride' }>, 'id' | 'cmd'>) => changes.save(fields.model, () => host.ask('usageOverride', fields)),
  };
}
