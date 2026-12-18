import { z } from 'zod';
import { ChatRefused } from '../runner.ts';

/** The `host` of the tools that take one: only this session's own host is reachable until sessions-across-hosts, and any other is refused with words. */
export const hostInput = z.string().min(1).max(100).optional();

export function ownHostOnly(host: string | undefined, own: string): void {
  if (host !== undefined && host !== own) throw new ChatRefused('session.host.notReachable', `The host "${host}" is not reachable yet: only this session's own host, "${own}", is`, { host, own });
}
