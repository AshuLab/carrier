import { ChevronDownIcon, HistoryIcon, CopyIcon, PauseIcon, PlayIcon, Trash2Icon } from '@/components/icons';
import { useEffect, useState, useSyncExternalStore } from 'react';
import { EmptyState } from '@/components/EmptyState';
import { Problem } from '@/components/Notice';
import { useAsk } from '@/components/Ask';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { Row, RowGroup } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Collapsible, CollapsibleContent, CollapsibleTrigger } from '@/components/ui/collapsible';
import { Input } from '@/components/ui/input';
import * as copy from '../../core/copy/copy.generated.ts';
import { dictationHistory, type DictationEntry } from '../../core/dictation/history.ts';
import type { RecordingPlayer } from '../../core/dictation/recording.ts';
import { clockWords } from '../../core/preferences/time.ts';
import { dayWords } from '../day-words.ts';
import { megabytes } from '../settings/model-words.ts';
import { SelectRow, SwitchRow, usePreferences } from '../settings/preference-rows.tsx';
import type { SettingsProps } from '../settings/settings-props.ts';
import { useResource } from '../useResource.ts';
import { durationWords } from './words.ts';

const locale = navigator.language;
const PAGE = 100;
const outcomes = ['pasted', 'cancelled', 'failed'] as const;

/** What was dictated, and what is kept of it. */
export function HistoryScreen({ preferences, dictation, recording }: SettingsProps) {
  const chosen = usePreferences(preferences);
  const { value } = useResource(dictation.kept);
  const [query, setQuery] = useState('');
  const [outcome, setOutcome] = useState<(typeof outcomes)[number] | 'all'>('all');
  const [limit, setLimit] = useState(PAGE);
  const [problem, setProblem] = useState<string>();
  const ask = useAsk();
  useEffect(() => recording.close, [recording]); // it goes quiet with the screen
  const run = (act: Promise<unknown>) => void act.then(() => setProblem(undefined), (error: Error) => setProblem(error.message));
  const { entries = [], audio } = value ?? {};
  const { days, matched } = dictationHistory(entries, { query, outcome: outcome === 'all' ? undefined : outcome, limit });
  const keepsText = chosen['dictation.history.keepText'];
  const deleteAudio = async () => {
    if ((await ask({ title: copy.dictationDeleteAllTitle(locale), detail: copy.dictationDeleteAllMessage(locale), action: copy.dictationDeleteAllAudio(locale), destructive: true })) !== undefined) run(dictation.deleteAllAudio());
  };
  const remove = async (id: string) => {
    if ((await ask({ title: copy.dictationDeleteTitle(locale), detail: copy.dictationDeleteMessage(locale), action: copy.dictationDelete(locale), destructive: true })) === undefined) return;
    if (recording.state().id === id) recording.close();
    run(dictation.remove(id));
  };
  return (
    <>
      <RowGroup title={copy.dictationGroupHistory(locale)}>
        <SwitchRow preferences={preferences} name="dictation.history.keepText" title={copy.dictationKeepText(locale)} detail={copy.dictationKeepTextDetail(locale)} />
        <SwitchRow preferences={preferences} name="dictation.history.keepAudio" disabled={keepsText === false} title={copy.dictationKeepAudio(locale)} detail={keepsText ? copy.dictationKeepAudioDetail(locale) : copy.dictationKeepAudioNeedsText(locale)} />
        <SelectRow preferences={preferences} name="dictation.history.deleteAudioAfter" title={copy.dictationDeleteAudio(locale)} detail={copy.dictationTranscriptsStay(locale)} choices={[7, 30, 90, 0].map((after) => ({ value: after, words: copy.dictationAudioLimit(locale, { days: after }) }))} />
        <Row title={copy.dictationAudioOnDiskTitle(locale)} detail={audio && audio.files > 0 ? copy.dictationAudioOnDisk(locale, { size: megabytes(audio.bytes), files: audio.files }) : copy.dictationAudioNone(locale)}><Button size="sm" variant="outline" disabled={(audio?.files ?? 0) === 0} onClick={() => void deleteAudio()}>{copy.dictationDeleteAllAudio(locale)}</Button></Row>
      </RowGroup>
      {problem && <Problem>{problem}</Problem>}
      <div className="flex gap-2">
        <Input type="search" aria-label={copy.dictationSearch(locale)} placeholder={copy.dictationSearch(locale)} value={query} onChange={({ target }) => setQuery(target.value)} />
        <ChoiceSelect label={copy.dictationOutcomeName(locale)} value={outcome} choices={[{ value: 'all' as const, words: copy.dictationFilterAll(locale) }, ...outcomes.map((which) => ({ value: which, words: copy.dictationOutcome(locale, { which: which === 'pasted' ? 'copied' : which }) }))]} choose={(next) => setOutcome(next)} />
      </div>
      {value && days.length === 0 && (
        <EmptyState icon={<HistoryIcon />} title={entries.length === 0 ? copy.dictationNoDictationsYet(locale) : copy.dictationNothingMatches(locale)} line={entries.length > 0 ? copy.dictationNoMatchLine(locale) : keepsText ? copy.dictationEmptyLine(locale) : copy.dictationEmptyKeepOff(locale)} />
      )}
      {days.map(({ day, entries: some }) => (
        <RowGroup key={day} title={dayWords(new Date(some[0]!.started))}>{some.map((entry) => <Entry key={entry.id} entry={entry} time={clockWords(Date.parse(entry.started), chosen, locale)} recording={recording} remove={() => void remove(entry.id)} />)}</RowGroup>
      ))}
      {matched > limit && <Button variant="ghost" size="sm" className="self-center" onClick={() => setLimit(limit + PAGE)}>{copy.dictationShowMore(locale, { count: Math.min(PAGE, matched - limit) })}</Button>}
    </>
  );
}

function Entry({ entry, time, recording, remove }: { entry: DictationEntry; time: string; recording: RecordingPlayer; remove(): void }) {
  const { id, text, cleaned, hasAudio, outcome, audio } = entry;
  const played = useSyncExternalStore(recording.subscribe, recording.state);
  const isPlaying = played.id === id && played.isPlaying;
  const [isCopied, setCopied] = useState(false);
  const take = () => void navigator.clipboard.writeText(cleaned ?? text).then(() => {
    setCopied(true);
    setTimeout(() => setCopied(false), 1500);
  });
  return (
    <div className="px-4 py-3 text-sm">
      <p className="whitespace-pre-wrap">{cleaned ?? text}</p>
      {cleaned !== undefined && cleaned !== text && <Collapsible className="mt-1"><CollapsibleTrigger render={<Button variant="ghost" size="xs" className="-ml-2 text-muted-foreground" />}>{copy.dictationAsRecognized(locale)}<ChevronDownIcon className="in-aria-expanded:rotate-180" /></CollapsibleTrigger><CollapsibleContent className="mt-1 text-xs whitespace-pre-wrap text-muted-foreground">{text}</CollapsibleContent></Collapsible>}
      <div className="mt-2 flex items-center gap-2 text-xs text-muted-foreground">
        <span className="flex-1">{time} · {copy.dictationWordsCount(locale, { count: text.split(/\s+/).filter(Boolean).length })} · {durationWords(audio)}</span>
        {cleaned !== undefined && <Badge variant="outline">{copy.dictationCleanedTag(locale)}</Badge>}
        {outcome !== 'pasted' && <Badge variant={outcome === 'failed' ? 'destructive' : 'outline'}>{copy.dictationOutcome(locale, { which: outcome })}</Badge>}
        {hasAudio && <Button variant="ghost" size="icon-xs" aria-label={isPlaying ? copy.dictationPause(locale) : copy.dictationPlay(locale, { title: time })} onClick={() => (isPlaying ? recording.pause() : void recording.play(id))}>{isPlaying ? <PauseIcon /> : <PlayIcon />}</Button>}
        <Button variant="ghost" size="icon-xs" title={isCopied ? copy.dictationCopied(locale) : copy.dictationCopyText(locale)} aria-label={copy.dictationCopyText(locale)} onClick={take}><CopyIcon /></Button>
        <Button variant="ghost" size="icon-xs" title={copy.dictationDeleteEntry(locale)} aria-label={copy.dictationDeleteEntry(locale)} onClick={remove}><Trash2Icon /></Button>
      </div>
      {played.id === id && played.problem && <p role="alert" className="text-xs text-destructive">{played.problem.message}</p>}
    </div>
  );
}
