import { cn } from 'cn';
import { AudioLinesIcon, CheckIcon, CopyIcon, PauseIcon, PlayIcon, SearchIcon, Trash2Icon } from '@/components/icons';
import { useEffect, useState, useSyncExternalStore, type ReactNode } from 'react';
import { Dot } from '@/components/Dot';
import { EmptyState } from '@/components/EmptyState';
import { Problem } from '@/components/Notice';
import { useAsk } from '@/components/Ask';
import { Row, RowGroup } from '@/components/Rows';
import { SearchField } from '@/components/SearchField';
import { Segmented } from '@/components/Segmented';
import { Button } from '@/components/ui/button';
import { Collapsible, CollapsibleContent, CollapsibleTrigger } from '@/components/ui/collapsible';
import * as copy from '../../core/copy/copy.generated.ts';
import { dictationHistory, type DictationEntry } from '../../core/dictation/history.ts';
import type { RecordingPlayer } from '../../core/dictation/recording.ts';
import { clockWords } from '../../core/preferences/time.ts';
import { dayWords } from '../day-words.ts';
import { megabytes } from '../settings/model-words.ts';
import { SelectRow, SwitchRow, usePreferences } from '../settings/preference-rows.tsx';
import type { SettingsProps } from '../settings/settings-props.ts';
import { useResource } from '../useResource.ts';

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
        <Row title={copy.dictationAudioOnDiskTitle(locale)} detail={audio && audio.files > 0 ? copy.dictationAudioOnDisk(locale, { size: megabytes(audio.bytes), files: audio.files }) : copy.dictationAudioNone(locale)}><Button size="sm" variant="destructive" className="rounded-full" disabled={(audio?.files ?? 0) === 0} onClick={() => void deleteAudio()}>{copy.dictationDeleteAllAudio(locale)}</Button></Row>
      </RowGroup>
      {problem && <Problem>{problem}</Problem>}
      <RowGroup>
        <div className="flex flex-col items-start gap-3 px-4 py-3">
          <SearchField label={copy.dictationSearch(locale)} query={query} setQuery={setQuery} />
          <Segmented label={copy.dictationOutcomeName(locale)} value={outcome} choices={[{ value: 'all' as const, words: copy.dictationFilterAll(locale) }, ...outcomes.map((which) => ({ value: which, words: copy.dictationOutcome(locale, { which }) }))]} choose={(next) => setOutcome(next)} />
        </div>
      </RowGroup>
      {value && days.length === 0 && (
        <RowGroup><EmptyState icon={entries.length === 0 ? <AudioLinesIcon /> : <SearchIcon />} title={entries.length === 0 ? copy.dictationNoDictationsYet(locale) : copy.dictationNothingMatches(locale)} line={entries.length > 0 ? copy.dictationNoMatchLine(locale) : keepsText ? copy.dictationEmptyLine(locale) : copy.dictationEmptyKeepOff(locale)} /></RowGroup>
      )}
      {days.map(({ day, entries: some }) => (
        <RowGroup key={day} title={dayWords(new Date(some[0]!.started))}>{some.map((entry) => <Entry key={entry.id} entry={entry} time={clockWords(Date.parse(entry.started), chosen, locale)} recording={recording} remove={() => void remove(entry.id)} />)}</RowGroup>
      ))}
      {matched > 0 && <p className="text-center text-xs text-muted-foreground">{copy.dictationShownOf(locale, { matched, total: entries.length })}</p>}
      {matched > limit && <Button variant="secondary" size="sm" className="self-center rounded-full" onClick={() => setLimit(limit + PAGE)}>{copy.dictationShowMore(locale, { count: Math.min(PAGE, matched - limit) })}</Button>}
    </>
  );
}

const dots = { pasted: 'good', cancelled: 'quiet', failed: 'bad' } as const;
const secondsWords = (seconds: number) => copy.dictationSeconds(locale, { seconds: new Intl.NumberFormat(locale, seconds < 10 ? { minimumFractionDigits: 1, maximumFractionDigits: 1 } : { maximumFractionDigits: 0 }).format(seconds) });

/** A dictation: when, what and how it went. It opens to what it was made with; its buttons wait for the pointer. */
function Entry({ entry, time, recording, remove }: { entry: DictationEntry; time: string; recording: RecordingPlayer; remove(): void }) {
  const { id, text, cleaned, hasAudio, outcome, audio, model, transcription, cleanupModel, cleanupSeconds } = entry;
  const played = useSyncExternalStore(recording.subscribe, recording.state);
  const isPlaying = played.id === id && played.isPlaying;
  const [isCopied, setCopied] = useState(false);
  const words = text.split(/\s+/).filter(Boolean).length;
  const take = () => void navigator.clipboard.writeText(cleaned ?? text).then(() => {
    setCopied(true);
    setTimeout(() => setCopied(false), 1500);
  });
  const facts = [
    [copy.dictationFieldModel(locale), model], [copy.dictationFieldTranscription(locale), copy.dictationTranscriptionValue(locale, { taken: transcription < 0.05 ? copy.dictationInstant(locale) : secondsWords(transcription), audio: secondsWords(audio) })],
    [copy.dictationFieldCleanup(locale), cleanupModel ? copy.dictationCleanupValue(locale, { model: cleanupModel, seconds: secondsWords(cleanupSeconds ?? 0) }) : copy.dictationNotUsed(locale)],
  ] as const;
  return (
    <Collapsible className="group/entry relative px-4 py-3 text-sm">
      <CollapsibleTrigger className="group/words flex w-full items-start gap-2.5 pr-16 text-left outline-none focus-visible:ring-2 focus-visible:ring-ring">
        <span className="w-16 shrink-0 pt-0.5 text-xs text-muted-foreground tabular-nums">{time}</span>
        <span className="flex min-w-0 flex-1 flex-col gap-1">
          <span className={cn('line-clamp-2 whitespace-pre-wrap group-aria-expanded/words:line-clamp-none', outcome === 'cancelled' && 'text-muted-foreground italic')}>{cleaned ?? text}</span>
          <span className="flex flex-wrap items-center gap-x-1 text-xs text-muted-foreground"><Dot tone={dots[outcome]} /><span className="font-medium text-foreground">{copy.dictationOutcome(locale, { which: outcome })}</span>{words > 0 && <span>· {copy.dictationWordsCount(locale, { count: words })}</span>}<span>· {secondsWords(audio)}</span>{cleaned !== undefined && <span className="text-primary">· {copy.dictationCleanedTag(locale)}</span>}</span>
        </span>
      </CollapsibleTrigger>
      <div className="absolute top-2.5 right-3 flex opacity-0 group-focus-within/entry:opacity-100 group-hover/entry:opacity-100 group-data-open/entry:opacity-100 pointer-coarse:opacity-100">
        <Button variant="ghost" size="icon-sm" title={isCopied ? copy.dictationCopied(locale) : copy.dictationCopyText(locale)} aria-label={copy.dictationCopyText(locale)} onClick={take}>{isCopied ? <CheckIcon /> : <CopyIcon />}</Button>
        <Button variant="ghost" size="icon-sm" title={copy.dictationDeleteEntry(locale)} aria-label={copy.dictationDeleteEntry(locale)} onClick={remove}><Trash2Icon /></Button>
      </div>
      <CollapsibleContent className="mt-2 ml-18.5 flex flex-col gap-2.5 border-t border-dashed pt-2.5 text-xs">
        {cleaned !== undefined && <Field name={copy.dictationAsRecognized(locale)}><p className="border-l-2 pl-2.5 whitespace-pre-wrap text-muted-foreground">{text}</p></Field>}
        <div className="grid gap-2 @2xl:grid-cols-3">{facts.map(([name, value]) => <Field key={name} name={name}>{value}</Field>)}</div>
        {hasAudio && <Field name={copy.dictationFieldAudio(locale)}><Button variant="secondary" size="icon-sm" className="rounded-full" aria-label={isPlaying ? copy.dictationPause(locale) : copy.dictationPlay(locale, { title: time })} onClick={() => (isPlaying ? recording.pause() : void recording.play(id))}>{isPlaying ? <PauseIcon /> : <PlayIcon />}</Button></Field>}
        {played.id === id && played.problem && <p role="alert" className="text-destructive">{played.problem.message}</p>}
      </CollapsibleContent>
    </Collapsible>
  );
}

const Field = ({ name, children }: { name: string; children: ReactNode }) => <div className="flex min-w-0 flex-col gap-0.5"><span className="text-[0.625rem] font-semibold tracking-wide text-muted-foreground uppercase">{name}</span><div className="wrap-anywhere">{children}</div></div>;
