import { Trash2Icon, XIcon } from '@/components/icons';
import { useSyncExternalStore, type ReactNode } from 'react';
import { useAsk } from '@/components/Ask';
import { RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import { Item, ItemActions, ItemContent, ItemTitle } from '@/components/ui/item';
import { Progress } from '@/components/ui/progress';
import { RadioGroup, RadioGroupItem } from '@/components/ui/radio-group';
import { Spinner } from '@/components/ui/spinner';
import type { ModelStatus } from '../../../../src/client/connection/protocol.ts';
import type { AudioModels, ModelUse } from '../../../../src/client/audio/models.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { useResource } from '../useResource.ts';
import { languageName, megabytes } from './model-words.ts';

const locale = navigator.language;
type Props = { audio: AudioModels; title: string; note?: string; use: ModelUse; language: string; shows(model: ModelStatus): boolean; /** The names of the last two columns, and what each says of a model. */ columns: [has: string, badge: string]; has(model: ModelStatus): ReactNode; badge(model: ModelStatus): ReactNode; /** What is lost with it. */ deleteWords(size: string): string };

/** How many languages a model takes, and whether it tells which one it hears. */
export const ModelLanguages = ({ model: { languages, ...model } }: { model: ModelStatus }) => (
  <>{languages.length === 1 ? copy.dictationLanguagesOnly(locale, { language: languageName(languages[0]!) }) : copy.dictationLanguagesCount(locale, { count: languages.length })}{model.does === 'hears' && model.detectsLanguage && <span className="block text-muted-foreground">{copy.dictationDetectsLanguage(locale)}</span>}</>
);

/** The speech models of this machine that do one thing: which is used, and downloading or deleting each. */
export function ModelList({ audio, title, note, use, language, shows, columns, has, badge, deleteWords }: Props) {
  const { models, lost } = useResource(audio);
  const { saving, problems } = useSyncExternalStore(audio.changes.subscribe, audio.changes.state);
  const ask = useAsk();
  const chosen = audio.chosen(language)[use];
  const remove = async ({ id, name, bytes }: ModelStatus) => {
    if ((await ask({ title: copy.dictationDeleteModelTitle(locale, { model: name }), detail: deleteWords(megabytes(bytes)), action: copy.dictationDelete(locale), destructive: true })) !== undefined) void audio.remove(id);
  };
  const failed = problems.models ?? lost;
  const inUse = models?.find(({ id }) => id === chosen);
  return (
    <RadioGroup aria-label={title} value={use === 'dictation' && inUse?.state.is !== 'ready' ? '' : chosen ?? ''} onValueChange={(id: string) => audio.choose(use, id)}>
      <RowGroup title={title} note={note}>
        {failed && <div className="flex items-center gap-3 px-4 py-3 text-sm"><p role="alert" className="flex-1 text-destructive">{failed.message}</p><Button size="sm" variant="secondary" onClick={() => void audio.refresh()}>{copy.pieceTryAgain(locale)}</Button></div>}
        {models === undefined && failed === undefined && <div className="flex items-center gap-2 px-4 py-3 text-sm text-muted-foreground"><Spinner />{copy.pieceChecking(locale)}</div>}
        {models && <div aria-hidden className="hidden gap-2.5 px-4 py-2.5 text-[0.625rem] font-semibold tracking-wide text-muted-foreground uppercase @2xl:flex"><span className="w-4" /><div className="grid flex-1 grid-cols-[minmax(0,1fr)_3.75rem_8.5rem_6.5rem] gap-2">{[copy.dictationColumnModel(locale), copy.dictationColumnSize(locale), ...columns].map((name) => <span key={name}>{name}</span>)}</div><span className="w-24" /></div>}
        {models?.filter(shows).map((model) => {
          const { id, name, state, bytes, languages, licence, card, inUse } = model;
          const isReady = state.is === 'ready';
          const why = problems[id]?.message ?? (state.is === 'failed' ? copy.dictationDownloadFailed(locale, { detail: state.error }) : undefined);
          return (
            <Item key={id} className="flex-nowrap rounded-none px-4 py-3">
              <RadioGroupItem value={id} aria-label={copy.dictationUseModel(locale, { model: name })} disabled={use === 'dictation' && isReady === false} />
              <ItemContent className="min-w-0 gap-1 @2xl:grid @2xl:grid-cols-[minmax(0,1fr)_3.75rem_8.5rem_6.5rem] @2xl:items-center @2xl:gap-2">
                <div className="min-w-0">
                  <ItemTitle>{name}</ItemTitle>
                  <p className="text-xs text-muted-foreground">{copy.dictationRecognizerPrefix(locale, { recognizer: copy.choiceRecognizerCarrier(locale) })}<a className="text-primary underline underline-offset-2" href={card} target="_blank" rel="noreferrer noopener" title={copy.dictationOpenCard(locale, { model: name })}>{licence}</a></p>
                  {why && <p role="alert" className="text-xs text-amber-600 dark:text-amber-400">{why}</p>}
                </div>
                <div className="flex flex-wrap items-center gap-2 text-xs @2xl:contents"><span className="tabular-nums">{megabytes(bytes)}</span><span title={languages.map(languageName).join(', ')}>{has(model)}</span><span>{badge(model)}</span></div>
              </ItemContent>
              <ItemActions className="min-w-24 justify-end">
              {state.is === 'downloading' && <><Progress aria-label={name} className="w-20" value={state.part * 100} /><Button variant="ghost" size="icon-sm" aria-label={copy.dictationCancelDownload(locale, { model: name })} onClick={() => void audio.cancel(id)}><XIcon /></Button></>}
              {(state.is === 'absent' || state.is === 'failed') && <Button size="sm" variant="secondary" disabled={saving.includes(id)} onClick={() => void audio.download(id)}>{state.is === 'failed' ? copy.dictationRetry(locale) : copy.dictationDownload(locale)}</Button>}
              {isReady && <Button variant="ghost" size="icon-sm" disabled={inUse || saving.includes(id)} title={inUse ? copy.callsDeleteBusy(locale) : undefined} aria-label={copy.dictationDeleteModel(locale, { model: name })} onClick={() => void remove(model)}><Trash2Icon /></Button>}
              </ItemActions>
            </Item>
          );
        })}
      </RowGroup>
    </RadioGroup>
  );
}
