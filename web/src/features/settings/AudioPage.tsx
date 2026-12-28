import { useEffect, useSyncExternalStore } from 'react';
import { MicIcon, PlayIcon, SquareIcon } from '@/components/icons';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import { Progress } from '@/components/ui/progress';
import type { AudioSide, AudioUse } from '../../../../src/client/audio/devices.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { SwitchRow, usePreferences } from './preference-rows.tsx';
import type { SettingsProps } from './settings-props.ts';

const locale = navigator.language;
const useNames: Record<AudioUse, string> = { dictation: copy.settingsPageDictation(locale), call: copy.settingsPageCalls(locale) };

export function AudioPage({ audio: { list, test }, preferences }: SettingsProps) {
  const { 'audio.shared': isShared } = usePreferences(preferences);
  useSyncExternalStore(list.subscribe, list.state);
  const { use: tested, level, failure } = useSyncExternalStore(test.subscribe, test.state);
  useEffect(() => test.stop, [test]); // the microphone closes with the page
  const devices = (side: AudioSide, use: AudioUse) => {
    const { devices: all, picked, isMissing, system } = list.row(side, use);
    const title = side === 'input' ? copy.dictationItemMicrophone(locale) : copy.audioOutput(locale);
    const outputDetail = isShared ? copy.audioOutputDetail(locale) : use === 'call' ? copy.audioOutputCallsDetail(locale) : copy.audioOutputDictationDetail(locale);
    const missing = isMissing && picked ? (system ? copy.audioMissing(locale, { name: picked.name, used: system }) : copy.audioMissingAll(locale, { name: picked.name })) : undefined;
    const choices = [{ value: '', words: system ? copy.audioAutomatic(locale, { name: system }) : copy.callsAutomatic(locale) }, ...[...all, ...(isMissing && picked ? [picked] : [])].map(({ id, name }) => ({ value: id, words: name }))];
    const isTested = side === 'input' && tested === use;
    const problem = side === 'input' && failure?.use === use ? failure.cause.message : missing;
    const why = isTested === false && test.isBusy() ? copy.audioTestBusy(locale) : undefined;
    const testWords = isTested ? copy.audioTestStop(locale) : copy.audioTest(locale);
    return (
      <Row key={side} title={title} detail={isTested ? copy.audioTestDetail(locale) : side === 'input' ? copy.audioInputDetail(locale) : outputDetail} problem={problem}>
        {isTested && <Progress aria-hidden className="w-22" value={level * 100} />}
        <ChoiceSelect label={title} value={picked?.id ?? ''} choices={choices} choose={(id) => list.pick(side, use, all.find((one) => one.id === id))} />
        {side === 'input'
          ? <Button size="icon-sm" variant="secondary" disabled={why !== undefined} aria-label={testWords} title={why ?? testWords} onClick={() => (isTested ? test.stop() : test.start(use))}>{isTested ? <SquareIcon className="fill-current" /> : <MicIcon />}</Button>
          : <Button size="icon-sm" variant="secondary" aria-label={copy.audioPlay(locale)} title={copy.audioPlay(locale)} onClick={() => void test.play(use).catch(() => {})}><PlayIcon className="fill-current" /></Button>}
      </Row>
    );
  };
  const both = (use: AudioUse) => [devices('input', use), devices('output', use)];
  return (
    <>
      <RowGroup title={copy.audioGroupDevices(locale)} note={copy.audioFooter(locale)}>
        <SwitchRow preferences={preferences} name="audio.shared" title={copy.audioShared(locale)} detail={copy.audioSharedDetail(locale)} />
        {isShared && both('dictation')}
      </RowGroup>
      {isShared || (['dictation', 'call'] as const).map((use) => <RowGroup key={use} title={useNames[use]}>{both(use)}</RowGroup>)}
    </>
  );
}
