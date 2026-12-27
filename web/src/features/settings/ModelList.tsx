import { DownloadIcon, Trash2Icon, XIcon } from '@/components/icons';
import { useSyncExternalStore, type ReactNode } from 'react';
import { useAsk } from '@/components/Ask';
import { RowGroup } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Item, ItemActions, ItemContent, ItemDescription, ItemTitle } from '@/components/ui/item';
import { Progress } from '@/components/ui/progress';
import { RadioGroup, RadioGroupItem } from '@/components/ui/radio-group';
import { Spinner } from '@/components/ui/spinner';
import type { ModelStatus } from '../../connection/protocol.ts';
import type { AudioModels, ModelUse } from '../../core/audio/models.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { useResource } from '../useResource.ts';
import { languageName, megabytes } from './model-words.ts';

const locale = navigator.language;
type Props = { audio: AudioModels; title: string; note?: string; use: ModelUse; language: string; shows(model: ModelStatus): boolean; detail(model: ModelStatus): ReactNode; /** What is lost with it. */ deleteWords(size: string): string };

/** The speech models of this machine that do one thing: which is used, and downloading or deleting each. */
export function ModelList({ audio, title, note, use, language, shows, detail, deleteWords }: Props) {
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
        {failed && <div className="flex items-center gap-3 px-4 py-3 text-sm"><p role="alert" className="flex-1 text-destructive">{failed.message}</p><Button size="sm" variant="outline" onClick={() => void audio.refresh()}>{copy.pieceTryAgain(locale)}</Button></div>}
        {models === undefined && failed === undefined && <div className="flex items-center gap-2 px-4 py-3 text-sm text-muted-foreground"><Spinner />{copy.pieceChecking(locale)}</div>}
        {models?.filter(shows).map((model) => {
          const { id, name, state, bytes, languages, card, inUse } = model;
          const isReady = state.is === 'ready';
          const why = problems[id]?.message ?? (state.is === 'failed' ? copy.dictationDownloadFailed(locale, { detail: state.error }) : undefined);
          return (
            <Item key={id} className="rounded-none px-4">
              <RadioGroupItem value={id} aria-label={copy.dictationUseModel(locale, { model: name })} disabled={use === 'dictation' && isReady === false} />
              <ItemContent className="min-w-40 gap-0.5">
                <ItemTitle><a className="font-medium underline-offset-3 hover:underline" href={card} target="_blank" rel="noreferrer noopener" title={copy.dictationOpenCard(locale, { model: name })}>{name}</a>{detail(model)}</ItemTitle>
                <ItemDescription className="text-xs" title={languages.map(languageName).join(', ')}>{megabytes(bytes)} · {languages.length === 1 ? copy.dictationLanguagesOnly(locale, { language: languageName(languages[0]!) }) : copy.dictationLanguagesCount(locale, { count: languages.length })}</ItemDescription>
                {why && <ItemDescription role="alert" className="line-clamp-none text-xs text-destructive">{why}</ItemDescription>}
              </ItemContent>
              <ItemActions>
              {state.is === 'downloading' && <><Progress aria-label={name} className="w-28" value={state.part * 100} /><Button variant="ghost" size="icon-sm" aria-label={copy.dictationCancelDownload(locale, { model: name })} onClick={() => void audio.cancel(id)}><XIcon /></Button></>}
              {(state.is === 'absent' || state.is === 'failed') && <Button size="sm" variant="outline" disabled={saving.includes(id)} onClick={() => void audio.download(id)}><DownloadIcon />{state.is === 'failed' ? copy.dictationRetry(locale) : copy.dictationDownload(locale)}</Button>}
              {isReady && <><Badge variant="secondary">{chosen === id ? copy.dictationStatusInUse(locale) : copy.dictationStatusDownloaded(locale)}</Badge><Button variant="ghost" size="icon-sm" disabled={inUse || saving.includes(id)} title={inUse ? copy.callsDeleteBusy(locale) : undefined} aria-label={copy.dictationDeleteModel(locale, { model: name })} onClick={() => void remove(model)}><Trash2Icon /></Button></>}
              </ItemActions>
            </Item>
          );
        })}
      </RowGroup>
    </RadioGroup>
  );
}
