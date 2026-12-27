import { PlayIcon } from '@/components/icons';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import { Switch } from '@/components/ui/switch';
import * as copy from '../../core/copy/copy.generated.ts';
import { comboWords, globalComboOf } from '../../core/preferences/global-keys.ts';
import { GlobalKeyRow } from '../settings/GlobalKeyRow.tsx';
import { SliderRow, SwitchRow, usePreferences } from '../settings/preference-rows.tsx';
import type { SettingsProps } from '../settings/settings-props.ts';

const locale = navigator.language;

/** Dictating in any app: only in the desktop app, which copies the text and does not paste it. */
export function GlobalScreen(props: SettingsProps & { desktop: NonNullable<SettingsProps['desktop']> }) {
  const { preferences, platform } = props;
  const chosen = usePreferences(preferences);
  const isLive = chosen['dictation.enabled'] && chosen['dictation.global'];
  const combo = globalComboOf(chosen['dictation.shortcut']);
  return (
    <>
      <RowGroup title={copy.dictationGroupGlobal(locale)}>
        <SwitchRow preferences={preferences} name="dictation.global" disabled={chosen['dictation.enabled'] === false} title={copy.dictationAnyApp(locale)} detail={copy.dictationAnyAppCopies(locale, { shortcut: combo ? comboWords(combo, platform.mac) : copy.keybindingsNone(locale) })} />
        <GlobalKeyRow {...props} name="dictation.shortcut" title={copy.dictationShortcutTitle(locale)} detail={copy.dictationShortcutAnyApp(locale)} />
      </RowGroup>
      <RowGroup title={copy.dictationGroupWidget(locale)}>
        <SwitchRow preferences={preferences} name="dictation.widget.preview" disabled={isLive === false} title={copy.dictationLiveText(locale)} detail={copy.dictationLiveTextDetail(locale)} />
        <Row title={copy.dictationPosition(locale)} detail={copy.dictationPositionDetail(locale)}>
          <ChoiceSelect label={copy.dictationPositionName(locale)} disabled={isLive === false} value={chosen['dictation.widget.spot'] ? 'custom' : chosen['dictation.widget.position']} choices={[{ value: 'top', words: copy.dictationPositionTop(locale) }, { value: 'bottom', words: copy.dictationPositionBottom(locale) }, ...(chosen['dictation.widget.spot'] ? [{ value: 'custom', words: copy.dictationPositionCustom(locale) }] : [])]} choose={(place) => {
            if (place === 'custom') return;
            preferences.set('dictation.widget.position', place as 'top' | 'bottom');
            preferences.set('dictation.widget.spot', undefined);
          }} />
        </Row>
      </RowGroup>
    </>
  );
}

const sounds = ['Tink', 'Pop', 'Glass'] as const;
export function SoundsScreen({ preferences, sounds: player }: SettingsProps) {
  const chosen = usePreferences(preferences);
  const row = (which: 'start' | 'end', title: string, detail: string) => (
    <Row title={title} detail={detail}>
      <Button variant="ghost" size="icon-sm" aria-label={copy.dictationPlay(locale, { title })} disabled={player === undefined} onClick={() => player?.try(which)}><PlayIcon /></Button>
      <ChoiceSelect label={title} disabled={chosen[`dictation.sound.${which}.on`] === false} value={chosen[`dictation.sound.${which}`]} choices={sounds.map((name) => ({ value: name, words: name }))} choose={(name) => preferences.set(`dictation.sound.${which}`, name)} />
      <Switch aria-label={title} checked={chosen[`dictation.sound.${which}.on`]} onCheckedChange={(on) => preferences.set(`dictation.sound.${which}.on`, on)} />
    </Row>
  );
  return (
    <RowGroup title={copy.dictationGroupSounds(locale)} note={copy.dictationSoundsFooter(locale)}>
      {row('start', copy.dictationStartSound(locale), copy.dictationStartSoundDetail(locale))}
      {row('end', copy.dictationEndSound(locale), copy.dictationEndSoundDetail(locale))}
      <SliderRow preferences={preferences} name="dictation.sound.volume" title={copy.dictationVolume(locale)} min={0} max={100} step={5} words={(volume) => `${volume}%`} />
    </RowGroup>
  );
}
