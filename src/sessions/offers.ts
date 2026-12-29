import { createHash } from 'node:crypto';
import type { accountColors, accountIcons, Providers } from '../config/providers.ts';
import type { AccountHarness } from '../harnesses/names.ts';

/**
 * What the host says it offers, which a client keeps for it ([ADR 0079](../../docs/adr/server/0079-a-host-says-its-own-models-and-accounts.md)): the chat agents as `agents` answers them,
 * the accounts with how each is named and drawn, whether it has scratch sessions, and the revision of all of it. It launches no agent and runs no probe, so asking it is cheap.
 */
export type OffersReply = {
  rev: string;
  /** This host has scratch sessions ([ADR 0105](../../docs/adr/sessions/0105-a-scratch-session-works-in-a-folder-of-its-own-that-is-never-a-project.md)); a host before them leaves it out, which a client reads as none. */
  scratch: true;
  keepBackground: true;
  /** This host's `send` accepts `steer: true` to steer an active turn; an older host leaves it out. */
  steer: true;
  /** This host takes `allowedHosts`, `allowHost` and `removeAllowedHost` (ADR 0126); an older host leaves it out and is asked none of them. */
  allowedHosts: true;
  /** This host takes `createSession`, a session a session of another host creates here (ADR 0126); an older host leaves it out and takes none. */
  createSession: true;
  agents: { name: string; harness: string; account: string; model?: string; found: boolean }[];
  accounts: { name: string; harness: AccountHarness; found: boolean; displayName?: string; label?: string; icon?: (typeof accountIcons)[number]; color?: (typeof accountColors)[number] }[];
};

/**
 * The accounts of `providers.json` as the client draws them: the name each has, whether its binary is found on this host (a chat agent says it for itself, but an account no agent names does not) and its icon, color and label,
 * nothing the host runs them with.
 */
export function accountsOffered(providers: Providers, found: (account: Providers[string]) => boolean): OffersReply['accounts'] {
  return Object.entries(providers).map(([name, account]) => ({
    name,
    harness: account.harness,
    found: found(account),
    ...(account.displayName !== undefined && { displayName: account.displayName }),
    ...(account.label !== undefined && { label: account.label }),
    ...(account.icon !== undefined && { icon: account.icon }),
    ...(account.color !== undefined && { color: account.color }),
  }));
}

/** The same JSON whatever order the keys were written in. */
function canonical(value: unknown): string {
  if (Array.isArray(value)) return `[${value.map(canonical).join(',')}]`;
  if (typeof value === 'object' && value !== null) {
    return `{${Object.entries(value)
      .filter(([, inner]) => inner !== undefined)
      .sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0))
      .map(([key, inner]) => `${JSON.stringify(key)}:${canonical(inner)}`)
      .join(',')}}`;
  }
  return JSON.stringify(value) ?? 'null';
}

/**
 * A short digest of everything that decides what a client keeps about this host: the chat agents (with whether each binary is found), the accounts of `providers.json` whole (the command, the folder and the arguments an agent
 * is launched with decide the models it lists) and, when the file is wrong, why. It is a digest of content and not a counter, so it is the same after the host restarts when nothing changed, and a client may keep an answer
 * across its own restarts for as long as it holds.
 */
export function contentRevision(content: unknown): string {
  return createHash('sha256').update(canonical(content)).digest('hex').slice(0, 16);
}

/** What decides the offers, which `offersDigest` digests. */
export type OffersDigestContent = { chosen: unknown; accounts: unknown; agents: unknown; found: Record<string, boolean> };

/**
 * The revision of the offers of a host that has scratch sessions, mid-turn steering, allowed hosts and takes sessions from another host: the flags are part of what it digests, so a host that gains them with an update says another revision
 * and a client that kept the offers it said before asks again ([ADR 0105](../../docs/adr/sessions/0105-a-scratch-session-works-in-a-folder-of-its-own-that-is-never-a-project.md)).
 */
export function offersDigest(content: OffersDigestContent): string {
  return contentRevision({ scratch: true, steer: true, allowedHosts: true, createSession: true, ...content });
}
