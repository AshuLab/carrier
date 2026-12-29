import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { timeAgoWords } from '../preferences/time.ts';
import { keysBeside } from './calls.ts';
import type { TrayActions, TrayFacts } from './facts.ts';
import type { TrayItem, TrayLine } from './item.ts';

const MOST_KEPT = 5;

/** The Dictation group of the Mac app's menu; nothing where there is no dictation. */
export function dictationItems({ dictation, preferences, mac, now, locale }: TrayFacts, { dictate, copyText, openSettings }: TrayActions): TrayItem[] {
  if (dictation === undefined) return [];
  // only what ended well, the newest first
  const kept = dictation.entries
    .filter(({ outcome }) => outcome === 'pasted')
    .toSorted((one, other) => other.started.localeCompare(one.started))
    .slice(0, MOST_KEPT)
    .map(({ id, started, text, cleaned }) => ({ id, age: timeAgoWords(Date.parse(started), now, preferences, locale), shown: cleaned ?? text }));
  const last = kept[0];
  const beside = last?.age ?? (preferences['dictation.history.keepText'] ? undefined : copy.statusTextNotKept(locale));
  const transcripts: TrayLine[] = kept.map(({ id, age, shown }) => ({ label: shown, icon: 'transcript', beside: age, key: `dictation/${id}`, run: () => copyText(shown) }));
  return [
    { heading: copy.statusDictationHeader(locale) },
    { label: copy.statusDictateNow(locale), icon: 'mic', ...keysBeside(preferences['dictation.shortcut'], mac), ...(dictation.canDictate && { run: dictate }) },
    { label: copy.statusCopyLastTranscript(locale), icon: 'copy', ...(beside && { beside }), ...(last && { run: () => copyText(last.shown) }) },
    { label: copy.statusLastTranscripts(locale), icon: 'history', items: [...transcripts, ...(transcripts.length > 0 ? ['line' as const] : []), { label: copy.statusOpenHistory(locale), icon: 'list', run: () => openSettings('dictation') }] },
    'line',
  ];
}
