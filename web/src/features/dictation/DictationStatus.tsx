import { useSyncExternalStore } from 'react';
import { Dot } from '@/components/Dot';
import { StatusCard } from '@/components/StatusCard';
import { Button } from '@/components/ui/button';
import { Switch } from '@/components/ui/switch';
import type { ModelStatus } from '../../../../src/client/connection/protocol.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { readiness } from '../../core/dictation/readiness.ts';
import { usePreferences } from '../settings/preference-rows.tsx';
import type { SettingsProps } from '../settings/settings-props.ts';

const locale = navigator.language;
const names = { microphone: copy.dictationItemMicrophone(locale), accessibility: copy.dictationItemAccessibility(locale) };
const states = { allowed: copy.dictationStateAllowed(locale), denied: copy.dictationStateNotAllowed(locale), notAsked: copy.dictationStateNotAsked(locale), ready: copy.dictationStateReady(locale), missing: copy.dictationStateNotOnDisk(locale), downloading: copy.dictationStateDownloading(locale) };
const settings = { microphone: copy.dictationOpenMicrophoneSettings(locale), accessibility: copy.dictationOpenAccessibilitySettings(locale) };

/** Whether it can dictate now, what that rests on and what to do about it, with the switch of Dictation. */
export function DictationStatus({ preferences, firstRun, model, open }: Pick<SettingsProps, 'preferences' | 'firstRun' | 'open'> & { model?: ModelStatus }) {
  const chosen = usePreferences(preferences);
  const { permissions } = useSyncExternalStore(firstRun.subscribe, firstRun.state);
  const isOn = chosen['dictation.enabled'];
  const { isBlocked, items, attention } = readiness({ permissions, isGlobal: chosen['dictation.global'], model });
  const notes = { microphone: copy.dictationNoteMicrophoneBlocked(locale), accessibility: copy.dictationNoteNoAccessibility(locale), model: copy.dictationNoteModelMissing(locale, { model: model?.name ?? '' }) };
  return (
    <StatusCard
      tone={isOn === false ? 'quiet' : attention > 0 ? 'attention' : 'good'}
      title={isOn === false ? copy.dictationReadyOff(locale) : isBlocked ? copy.dictationReadyBlocked(locale) : copy.dictationReadyTitle(locale, { attention })}
      action={<Switch className="self-start" aria-label={copy.dictationSwitch(locale)} checked={isOn} onCheckedChange={(on) => preferences.set('dictation.enabled', on)} />}
    >
      {isOn === false ? copy.dictationNoteOff(locale) : (
        <>
          <ul className="flex flex-wrap gap-x-3.5 gap-y-1">{items.map(({ of, is, mark }) => <li key={of} className="flex items-center gap-1.5"><Dot tone={mark} />{copy.dictationItemLine(locale, { title: of === 'model' ? model!.name : names[of], state: states[is] })}</li>)}</ul>
          {items.filter(({ mark }) => mark === 'attention').map(({ of }) => <p key={of}>{notes[of]}</p>)}
          {items.some(({ of, is }) => of === 'microphone' && is === 'notAsked') && <p>{copy.dictationNoteAskedFirst(locale)}</p>}
          {items.map(({ of, mark }) => mark === 'attention' && of !== 'model' && <Button key={of} size="sm" variant="secondary" onClick={() => (permissions?.find(({ name }) => name === of)?.offer === 'openSettings' ? firstRun.openSettings(of) : open('permissions'))}>{settings[of]}</Button>)}
        </>
      )}
    </StatusCard>
  );
}
