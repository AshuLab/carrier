import { useEffect, useSyncExternalStore } from 'react';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import { Progress } from '@/components/ui/progress';
import type { AudioSide, AudioUse } from '../../core/audio/devices.ts';
import * as copy from '../../core/copy/copy.generated.ts';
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
    return (
      <Row key={side} title={title} detail={side === 'input' ? copy.audioInputDetail(locale) : outputDetail} problem={missing}>
        <ChoiceSelect label={title} value={picked?.id ?? ''} choices={choices} choose={(id) => list.pick(side, use, all.find((one) => one.id === id))} />
      </Row>
    );
  };
  const group = (use: AudioUse) => (
    <RowGroup key={use} title={isShared ? copy.audioGroupDevices(locale) : useNames[use]} note={copy.audioFooter(locale)}>
      {devices('input', use)}
      <Row title={copy.audioTest(locale)} detail={copy.audioTestDetail(locale)} problem={failure?.use === use ? failure.cause.message : undefined}>
        {tested === use && <Progress aria-label={copy.dictationItemMicrophone(locale)} className="w-32" value={level * 100} />}
        <Button size="sm" variant="outline" disabled={tested !== use && test.isBusy()} title={test.isBusy() ? copy.audioTestBusy(locale) : undefined} onClick={() => (tested === use ? test.stop() : test.start(use))}>{tested === use ? copy.audioTestStop(locale) : copy.audioTest(locale)}</Button>
      </Row>
      {devices('output', use)}
      <Row title={copy.audioPlay(locale)}><Button size="sm" variant="outline" onClick={() => void test.play(use).catch(() => {})}>{copy.audioPlay(locale)}</Button></Row>
    </RowGroup>
  );
  return (
    <>
      <RowGroup><SwitchRow preferences={preferences} name="audio.shared" title={copy.audioShared(locale)} detail={copy.audioSharedDetail(locale)} /></RowGroup>
      {isShared ? group('dictation') : (['dictation', 'call'] as const).map(group)}
    </>
  );
}
