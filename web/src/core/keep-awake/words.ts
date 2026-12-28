import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { Preferences } from '../../../../src/client/preferences/preferences.ts';
import { lengthOf, type AwakeBlock, type AwakeDecision } from './rules.ts';

export function lengthWords(minutes: number, locale: string): string {
  if (minutes === 0) return copy.awakeLengthForever(locale);
  return minutes >= 60 && minutes % 60 === 0 ? copy.awakeLengthHours(locale, { hours: minutes / 60 }) : copy.awakeMinutes(locale, { minutes });
}
export const graceWords = (minutes: number, locale: string) => (minutes === 0 ? copy.awakeGraceNow(locale) : copy.awakeMinutes(locale, { minutes }));
export function batteryWords(rule: Preferences['awake.battery'], locale: string): string {
  if (rule === 'never') return copy.awakeBatteryNever(locale);
  return rule === 'pluggedIn' ? copy.awakeBatteryPluggedIn(locale) : copy.awakeBatteryBelow(locale, { percent: Number(rule.slice('below'.length)) });
}

/** Rounded up, so it never says 0 while there is time left. */
export function remainingWords(milliseconds: number, locale: string): string {
  const all = Math.ceil(Math.max(milliseconds, 0) / 60_000);
  const [hours, minutes] = [Math.floor(all / 60), all % 60];
  if (all < 1) return copy.awakeRemainingUnderMinute(locale);
  if (hours === 0) return copy.awakeMinutes(locale, { minutes });
  return minutes === 0 ? copy.awakeRemainingHours(locale, { hours }) : copy.awakeRemainingHoursMinutes(locale, { hours, minutes });
}

/** The state and what ends it. */
export function statusWords({ reason, blocked }: AwakeDecision, preferences: Preferences, now: number, locale: string): string {
  if (blocked !== undefined) return blocked.by === 'low' ? copy.awakeStatusBatteryLow(locale, { percent: blocked.percent }) : copy.awakeStatusOnBattery(locale);
  if (reason === undefined) return preferences['awake.agents'] ? copy.awakeStatusOffAgents(locale) : copy.awakeStatusOff(locale);
  if (reason.by === 'agents') return copy.awakeStatusAgents(locale);
  if (reason.until === undefined) return copy.awakeStatusManualForever(locale);
  const remaining = remainingWords(reason.until - now, locale);
  return reason.by === 'grace' ? copy.awakeStatusGrace(locale, { remaining }) : copy.awakeStatusManual(locale, { remaining });
}

/** What a press does: stops the one by hand, or starts one of the length the person chose. */
export function toggleWords({ reason }: AwakeDecision, preferences: Preferences, locale: string): string {
  if (reason?.by === 'hand') return copy.awakeStop(locale);
  const minutes = lengthOf(preferences['awake.minutes']);
  return minutes === 0 ? copy.awakeKeep(locale) : copy.awakeKeepFor(locale, { length: lengthWords(minutes, locale) });
}

/** It ended by itself. */
export function endedWords(blocked: AwakeBlock | undefined, locale: string): { title: string; body: string } {
  if (blocked === undefined) return { title: copy.awakeEndedTitle(locale), body: copy.awakeEndedBody(locale) };
  return { title: copy.awakePausedTitle(locale), body: blocked.by === 'low' ? copy.awakeEndedBatteryLow(locale, { percent: blocked.percent }) : copy.awakeEndedOnBattery(locale) };
}
/** It was asked for and cannot begin. */
export const waitingWords = (blocked: AwakeBlock, locale: string): { title: string; body: string } => ({
  title: copy.awakeWaitingTitle(locale),
  body: blocked.by === 'low' ? copy.awakeWaitingBatteryLow(locale, { percent: blocked.percent }) : copy.awakeWaitingOnBattery(locale),
});
