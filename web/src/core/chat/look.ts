import type { Preferences } from '../../../../src/client/preferences/preferences.ts';
import type { ListedSession } from '../../../../src/client/sessions/sessions.ts';
import type { Call, FeedRow, Row } from './feed/rows.ts';

// What the person chose on the Chat page of Settings, for what a conversation shows; how it is drawn is the page's.

/** Whether Return pressed so sends the message; if not, it makes a new line. `mod` is ⌘ on a Mac and Ctrl elsewhere. */
export const returnSends = (key: Preferences['chat.sendKey'], { mod, shift }: { mod: boolean; shift: boolean }) => shift === false && mod === (key === 'commandReturn');

/** The rows the person wants: with the tools hidden no call shows, nor what the agent thinks without the reasoning. A run left with nothing goes. */
export function shownRows(rows: FeedRow[], { 'chat.toolOutput': tools, 'chat.showReasoning': reasoning }: Preferences): FeedRow[] {
  if (tools !== 'hidden' && reasoning) return rows;
  return rows.flatMap((row): FeedRow[] => {
    if (row.row !== 'tools') return [row];
    const left = { ...row, calls: tools === 'hidden' ? [] : row.calls, thoughts: reasoning ? row.thoughts : [] };
    return left.calls.length + left.thoughts.length + left.subagents.length === 0 ? [] : [left];
  });
}

const opens = (failed: boolean, { 'chat.toolOutput': tools, 'chat.opensFailedCalls': opensFailed }: Preferences) => tools === 'expanded' || (tools === 'collapsed' && failed && opensFailed);
/** Whether it is open before the person touches it. */
export const callStartsOpen = ({ status }: Pick<Call, 'status'>, chosen: Preferences) => opens(status === 'failed', chosen);
export const runStartsOpen = ({ calls }: Pick<Row<'tools'>, 'calls'>, chosen: Preferences) => opens(calls.some(({ status }) => status === 'failed'), chosen);

/** Whether the person can write in it: a past session is only read, and a call is spoken unless they want its box. */
export const hasMessageBox = ({ archived, call }: Pick<ListedSession, 'archived' | 'call'>, chosen: Preferences) => archived === false && (call !== true || chosen['call.messageBox']);

/** What is under an answer: nothing until it is looked at, unless it is the last one or the person wants it always. */
export function footerParts({ pointed, last }: { pointed: boolean; last: boolean }, chosen: Preferences) {
  const when = chosen['chat.footerShows'];
  if ((pointed || when === 'always' || (when === 'last' && last)) === false) return undefined;
  return { time: chosen['chat.footerTime'], duration: chosen['chat.footerDuration'], numbers: chosen['chat.footerNumbers'] };
}

/** How wide a conversation is, as on the Mac. */
export const messageWidths: Record<Preferences['appearance.messageWidth'], number> = { narrow: 640, medium: 760, wide: 880, ultraWide: 1040, widest: 1280 };
