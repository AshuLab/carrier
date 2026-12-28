import { useSyncExternalStore } from 'react';
import { Notice, Problem } from '@/components/Notice';
import { Button } from '@/components/ui/button';
import { Progress } from '@/components/ui/progress';
import { callNeeds } from '../../../../src/client/audio/models.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { useResource } from '../useResource.ts';
import { megabytes } from './model-words.ts';
import { usePreferences } from './preference-rows.tsx';
import type { SettingsProps } from './settings-props.ts';

const locale = navigator.language;

/** What is left to download of the models of a call; nothing when it can be made. */
export function CallNeedsNotice({ models, calls, preferences }: Pick<SettingsProps, 'models' | 'calls' | 'preferences'>) {
  const { models: all = [] } = useResource(models);
  const { saving } = useSyncExternalStore(models.changes.subscribe, models.changes.state);
  const chosen = usePreferences(preferences);
  const needs = callNeeds(all, { ear: chosen['call.listeningModel'], voice: chosen['call.voiceModel'] }, calls.language());
  if (needs === undefined) return null;
  if (needs.is === 'downloading') {
    const words = copy.callsVoiceDownloading(locale, { percent: String(Math.round(needs.part * 100)) });
    return <Notice><span role="status" className="flex items-center gap-3"><Progress aria-label={words} className="flex-1" value={needs.part * 100} />{words}</span></Notice>;
  }
  const fetch = (words: string) => <Button size="xs" variant="secondary" disabled={needs.ids.some((id) => saving.includes(id))} onClick={() => needs.ids.forEach((id) => void models.download(id))}>{words}</Button>;
  if (needs.is === 'failed') return <Problem action={fetch(copy.dictationRetry(locale))}>{copy.callsModelsFailed(locale, { cause: needs.error })}</Problem>;
  return <Notice action={fetch(copy.dictationDownload(locale))}>{copy.callsModelsMissing(locale, { size: megabytes(needs.bytes) })}</Notice>;
}
