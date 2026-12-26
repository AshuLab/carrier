import type { TrayIcon } from '../../../web/src/core/tray/item.ts';

export type SystemColor = 'orange' | 'purple' | 'green' | 'blue' | 'gray';

/** What the Mac draws for each line: the names and colours of the Mac app's menu. One with no colour takes the text's. */
export const symbols: Record<TrayIcon, { name: string; color?: SystemColor }> = {
  needsYou: { name: 'circle.fill', color: 'orange' },
  working: { name: 'circle.fill', color: 'purple' },
  unread: { name: 'circle.fill', color: 'green' },
  quiet: { name: 'circle' },
  new: { name: 'plus' },
  scratch: { name: 'pencil' },
  cup: { name: 'cup.and.saucer' },
  cupFull: { name: 'cup.and.saucer.fill' },
  lengths: { name: 'timer' },
  settings: { name: 'gearshape' },
  fleetRunning: { name: 'circle.fill', color: 'green' },
  fleetStopped: { name: 'circle.fill', color: 'gray' },
  start: { name: 'play.fill' },
  pause: { name: 'pause.fill' },
  check: { name: 'arrow.clockwise' },
  stop: { name: 'stop.fill' },
  epicNeedsYou: { name: 'exclamationmark.circle.fill', color: 'orange' },
  epicRunning: { name: 'circle.dotted', color: 'green' },
  epicWaiting: { name: 'circle', color: 'gray' },
  epicReady: { name: 'checkmark.circle.fill', color: 'blue' },
  window: { name: 'macwindow' },
  about: { name: 'info.circle' },
  quit: { name: 'power' },
};
