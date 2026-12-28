import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { holds } from '../keep-awake/rules.ts';
import type { TrayFacts } from './facts.ts';
import { waiting } from './sessions.ts';

/** What the icon shows: Carrier's logo, whose trail moves while epics run, how many do, a dot when something waits for the person, and a cup while the machine is held awake. */
export type TrayFace = { count: number; dot: boolean; moves: boolean; awake: boolean; tip: string };

export function trayFace(facts: TrayFacts): TrayFace {
  const { fleet: { snapshot }, awake, preferences, locale } = facts;
  const count = snapshot?.epics.filter(({ status }) => status === 'running').length ?? 0;
  const dot = waiting(facts) > 0 || (snapshot !== undefined && (snapshot.problem !== null || snapshot.epics.some(({ status }) => status === 'needs_human')));
  const isAwake = holds(awake.decision);
  const said = [
    count > 0 && copy.epicsByState(locale, { state: 'running', count }),
    dot && copy.iconWords(locale, { part: 'needsYou' }),
    isAwake && copy.iconWords(locale, { part: 'other' }),
  ].filter(Boolean).join(', ');
  return { count, dot, moves: count > 0 && preferences['menu.animate'], awake: isAwake, tip: said.charAt(0).toUpperCase() + said.slice(1) };
}
