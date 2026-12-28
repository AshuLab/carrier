import { useEffect, useState, useSyncExternalStore } from 'react';
import { PlayIcon, SquareIcon } from '@/components/icons';
import { Problem } from '@/components/Notice';
import { Segmented } from '@/components/Segmented';
import { Button } from '@/components/ui/button';
import { Item, ItemActions, ItemContent, ItemDescription, ItemTitle } from '@/components/ui/item';
import { Label } from '@/components/ui/label';
import { RadioGroup, RadioGroupItem } from '@/components/ui/radio-group';
import { Spinner } from '@/components/ui/spinner';
import type { SpeakingModel } from '../../../../src/client/audio/models.ts';
import type { CallLanguage } from '../../../../src/client/call/language.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { usePreferences } from './preference-rows.tsx';
import type { SettingsProps } from './settings-props.ts';

const locale = navigator.language;
type Kind = 'other' | 'female' | 'male';
type Props = Pick<SettingsProps, 'voiceSample' | 'calls' | 'preferences'> & { model: SpeakingModel; language: CallLanguage };

/** The voices of a model, with a button that says a phrase in each. It is another one for each model and language (`key`), so that a filter left on never shows none. */
export function CallVoices({ model, language, voiceSample, calls, preferences }: Props) {
  const { voices } = model;
  const saved = usePreferences(preferences)['call.voice'];
  const { voice: sounds, isSounding, problem } = useSyncExternalStore(voiceSample.subscribe, voiceSample.state);
  const isInCall = useSyncExternalStore(calls.subscribe, () => ['off', 'stopped'].includes(calls.state().phase) === false);
  const [kind, setKind] = useState<Kind>('other');
  useEffect(() => voiceSample.stop, [voiceSample, isInCall]);
  const chosen = (voices.find(({ id }) => id === saved) ?? voices[0])?.id;
  const isThere = model.state.is === 'ready'; // hearing a voice never starts a download nobody asked for
  const why = isThere === false ? copy.callsListenNeedsDownload(locale) : isInCall ? copy.callsListenInCall(locale) : undefined;
  return (
    <section className="flex flex-col gap-2">
      <div className="flex min-h-7 items-center gap-2 px-1">
        <h2 className="flex-1 text-sm font-medium">{copy.callsVoice(locale)}</h2>
        {new Set(voices.map(({ female }) => female)).size > 1 && <Segmented<Kind> label={copy.callsVoice(locale)} value={kind} choices={(['other', 'female', 'male'] as const).map((one) => ({ value: one, words: copy.callsVoiceFilter(locale, { kind: one }) }))} choose={setKind} />}
      </div>
      {problem && <Problem>{problem.message}</Problem>}
      <RadioGroup aria-label={copy.callsVoice(locale)} value={chosen ?? ''} onValueChange={(id: string) => preferences.set('call.voice', id)} className="grid grid-cols-[repeat(auto-fill,minmax(12rem,1fr))] gap-2">
        {voices.filter(({ female }) => kind === 'other' || female === (kind === 'female')).map((voice) => {
          const { id, name, female, trait } = voice;
          const isMine = sounds === id;
          const words = isMine ? copy.callsListenStop(locale) : copy.callsListen(locale, { name });
          return (
            <Item key={id} variant="outline" size="sm" className="relative flex-nowrap has-data-checked:border-primary has-data-checked:bg-primary/5">
              <RadioGroupItem value={id} id={`voice-${id}`} />
              <ItemContent className="min-w-0 gap-0.5">
                <ItemTitle><Label htmlFor={`voice-${id}`} className="after:absolute after:inset-0">{name}</Label></ItemTitle>
                <ItemDescription className="text-xs">{isMine && isSounding === false ? copy.callsVoiceActivating(locale) : copy.callsVoiceDescribed(locale, { kind: copy.callsVoiceKind(locale, { kind: female ? 'female' : 'other' }), trait: copy.callsVoiceTrait(locale, { trait }) })}</ItemDescription>
              </ItemContent>
              <ItemActions className="relative">
                <Button variant="secondary" size="icon-sm" disabled={why !== undefined} title={why ?? words} aria-label={words} onClick={() => void voiceSample.play({ model: model.id, voice, language })}>{isMine ? (isSounding ? <SquareIcon /> : <Spinner role="presentation" />) : <PlayIcon className="fill-current" />}</Button>
              </ItemActions>
            </Item>
          );
        })}
      </RadioGroup>
    </section>
  );
}
