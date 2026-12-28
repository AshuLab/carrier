import type { Preferences } from '../../../../src/client/preferences/preferences.ts';

// When the machine is held awake, the rules of the Mac app's (docs/macos/keep-awake.md). A time is in milliseconds.

/** The lengths of one asked for by hand, in minutes; 0 is until it is turned off. */
export const awakeLengths = [30, 60, 120, 300, 0] as const;
export const graceLengths = [0, 5, 15, 30] as const;
/** A length that is none of the choices is the default. */
export const lengthOf = (minutes: number) => ((awakeLengths as readonly number[]).includes(minutes) ? minutes : 60);

/** A machine with no battery is never on one. */
export type Power = { onBattery: boolean; percent?: number };
/** What the person asked for by hand; with no `until`, until they turn it off. */
export type ByHand = { minutes: number; until?: number };
export type AwakeReason = { by: 'hand'; until?: number } | { by: 'agents' } | { by: 'grace'; until: number };
/** What keeps it from holding though something asks. */
export type AwakeBlock = { by: 'low'; percent: number } | { by: 'unplugged' };
export type AwakeDecision = { reason?: AwakeReason; blocked?: AwakeBlock };
export const holds = ({ reason, blocked }: AwakeDecision) => reason !== undefined && blocked === undefined;

const limits = { below30: 30, below20: 20, below10: 10 } as const;
function blockOf(rule: Preferences['awake.battery'], { onBattery, percent }: Power): AwakeBlock | undefined {
  if (onBattery === false || rule === 'never') return undefined;
  if (rule === 'pluggedIn') return { by: 'unplugged' };
  return percent !== undefined && percent < limits[rule] ? { by: 'low', percent } : undefined;
}

type Facts = { now: number; byHand?: ByHand; preferences: Preferences; working: boolean; /** When work was last seen. */ worked?: number; power: Power };

/** By hand wins over the agents, whose own holds for a while after they end. */
export function decideAwake({ now, byHand, preferences, working, worked, power }: Facts): AwakeDecision {
  const reasonOf = (): AwakeReason | undefined => {
    if (byHand !== undefined && (byHand.until === undefined || byHand.until > now)) return { by: 'hand', until: byHand.until };
    if (preferences['awake.agents'] === false) return undefined;
    if (working) return { by: 'agents' };
    const until = (worked ?? -Infinity) + preferences['awake.grace'] * 60_000;
    return until > now ? { by: 'grace', until } : undefined;
  };
  const reason = reasonOf();
  return { reason, blocked: reason && blockOf(preferences['awake.battery'], power) };
}

/** When the decision changes by itself. */
export const endOf = ({ reason }: AwakeDecision) => (reason !== undefined && 'until' in reason ? reason.until : undefined);
