import { phaseWords } from '../../../../src/client/call/call.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { comboWords, globalComboOf } from '../preferences/global-keys.ts';
import type { TrayActions, TrayFacts } from './facts.ts';
import type { TrayItem, TrayLine } from './item.ts';

/** The keys of an action beside its line. */
export function keysBeside(stored: string, mac: boolean): { beside?: string } {
  const combo = globalComboOf(stored);
  return combo === undefined ? {} : { beside: comboWords(combo, mac) };
}

/** The Call group of the Mac app's menu; nothing where there are no calls. */
export function callItems({ call, preferences, mac, locale }: TrayFacts, { toggleCall, toggleMute, answerCall, showCall, openSettings }: TrayActions): TrayItem[] {
  if (call === undefined) return [];
  const settings: TrayLine = { label: copy.callsSettings(locale), icon: 'settings', key: 'callSettings', run: () => openSettings('calls') };
  if (call.phase === 'off') {
    return [
      { heading: copy.settingsPageCalls(locale) },
      { label: copy.callsStart(locale), icon: 'call', ...keysBeside(preferences['call.shortcut.call'], mac), run: toggleCall },
      ...(call.hasLast ? [{ label: copy.callsSeeLast(locale), icon: 'conversation', run: showCall } as const] : []),
      settings,
      'line',
    ];
  }
  const { request, muted } = call;
  const asked: TrayLine[] = request === undefined ? [] : [
    { label: request.questions?.[0]?.question ?? request.tool, icon: 'needsYou', key: 'callRequest', ...(request.arg && { beside: request.arg }) },
    ...(request.questions === undefined
      ? [
          { label: copy.callsAllow(locale), icon: 'allow', run: () => answerCall(true) } as const,
          { label: copy.callsReject(locale), icon: 'reject', run: () => answerCall(false) } as const,
        ]
      : []),
  ];
  return [
    { heading: copy.callsMenuHeader(locale, { state: request === undefined ? phaseWords(call, locale) : copy.callsWaitsForYou(locale) }) },
    ...asked,
    { label: copy.callsSeeConversation(locale), icon: 'conversation', run: showCall },
    { label: muted ? copy.callsMenuUnmute(locale) : copy.callsMenuMute(locale), icon: muted ? 'mic' : 'micOff', key: 'muteCall', ...keysBeside(preferences['call.shortcut.mute'], mac), run: toggleMute },
    { label: copy.callsHangUp(locale), icon: 'hangUp', ...keysBeside(preferences['call.shortcut.hangUp'], mac), run: toggleCall },
    settings,
    'line',
  ];
}
