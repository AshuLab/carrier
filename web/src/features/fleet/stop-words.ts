import { OTHER, type Ask } from '@/components/Ask';
import type { StopAnswer, StopQuestion } from '../../core/app/commands.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';

const locale = navigator.language;

/** Asks how Fleet stops while its agents work: when they finish, if it can wait, or now. */
export async function askToStop(ask: Ask, { agents, epics, canFinish }: StopQuestion): Promise<StopAnswer> {
  const title = copy.alertStopTitle(locale);
  const said = canFinish
    ? await ask({ title, detail: copy.stopChoiceMessage(locale, { running: agents }), action: copy.stopChoiceFinish(locale), other: copy.stopChoiceNow(locale) })
    : await ask({ title, detail: copy.alertStopMessage(locale, { running: epics }), action: copy.epicsToolbarStopCarrier(locale), destructive: true });
  if (said === undefined) return undefined;
  return canFinish && said !== OTHER ? 'whenFinished' : 'now';
}
