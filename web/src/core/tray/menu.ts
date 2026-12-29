import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { awakeLengths, holds } from '../keep-awake/rules.ts';
import { lengthWords, statusWords, toggleWords } from '../keep-awake/words.ts';
import { callItems } from './calls.ts';
import { dictationItems } from './dictation.ts';
import type { TrayActions, TrayFacts } from './facts.ts';
import { fleetItems } from './fleet.ts';
import type { TrayItem, TrayLine } from './item.ts';
import { sessionItems } from './sessions.ts';

// The menu of the tray, or of the Mac's menu bar: the groups of the Mac app's (docs/macos/app-shell.md), but for terminals, which have nothing here yet.

function sleepItem({ awake: { decision, byHand, now }, preferences, locale }: TrayFacts, { toggleAwake, awakeFor, openSettings }: TrayActions): TrayLine {
  const lengths = awakeLengths.map((minutes): TrayItem => ({ label: lengthWords(minutes, locale), checked: byHand?.minutes === minutes, run: () => awakeFor(minutes) }));
  const icon = holds(decision) ? 'cupFull' : 'cup';
  const status = statusWords(decision, preferences, now, locale);
  return {
    label: copy.awakeMenuSleep(locale),
    icon,
    ...(holds(decision) && { beside: status }),
    items: [
      { label: toggleWords(decision, preferences, locale), icon, detail: status, key: 'toggleAwake', run: toggleAwake },
      { label: copy.awakeMenuLengths(locale), icon: 'lengths', items: lengths },
      'line',
      { label: copy.awakeMenuSettings(locale), icon: 'settings', run: () => openSettings('keepAwake') },
    ],
  };
}

export function trayMenu(facts: TrayFacts, actions: TrayActions): TrayItem[] {
  const { locale } = facts;
  return [
    ...callItems(facts, actions),
    ...sessionItems(facts, actions),
    'line',
    ...dictationItems(facts, actions),
    sleepItem(facts, actions),
    'line',
    ...fleetItems(facts, actions),
    'line',
    { label: copy.menuItem(locale, { which: 'openWindow' }), icon: 'window', role: 'open', keys: 'CommandOrControl+O' },
    { label: copy.menuItem(locale, { which: 'settings' }), icon: 'settings', run: () => actions.openSettings(), keys: 'CommandOrControl+,' },
    { label: copy.menuItem(locale, { which: 'aboutCarrier' }), icon: 'about', role: 'about' },
    { label: copy.menuItem(locale, { which: 'quitCarrier' }), icon: 'quit', role: 'quit', keys: 'CommandOrControl+Q' },
  ];
}
