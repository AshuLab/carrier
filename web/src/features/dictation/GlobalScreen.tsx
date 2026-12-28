import { PlayIcon } from '@/components/icons';
import { useSyncExternalStore } from 'react';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { Notice } from '@/components/Notice';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import { Switch } from '@/components/ui/switch';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { permissionsInTheWay } from '../../core/onboarding/onboarding.ts';
import { comboWords, globalComboOf } from '../../core/preferences/global-keys.ts';
import { GlobalKeyRow } from '../settings/GlobalKeyRow.tsx';
import { choicesOf, SegmentedRow, SliderRow, SwitchRow, usePreferences } from '../settings/preference-rows.tsx';
import type { SettingsProps } from '../settings/settings-props.ts';
import { WidgetGroup } from './WidgetGroup.tsx';

const locale = navigator.language;

/** Dictating in any app: only in the desktop app. On a Mac the text is pasted where the cursor is, elsewhere it is copied. */
export function GlobalScreen(props: SettingsProps & { desktop: NonNullable<SettingsProps['desktop']> }) {
  const { preferences, platform, firstRun, open } = props;
  const chosen = usePreferences(preferences);
  const combo = globalComboOf(chosen['dictation.shortcut']);
  const { permissions } = useSyncExternalStore(firstRun.subscribe, firstRun.state);
  const shortcut = combo ? comboWords(combo, platform.mac) : copy.keybindingsNone(locale);
  return (
    <>
      {permissionsInTheWay(permissions, chosen).includes('accessibility') && <Notice title={copy.dictationNoticeAccessibility(locale)} action={<Button size="sm" variant="secondary" onClick={() => open('permissions')}>{copy.permissionsOpen(locale)}</Button>}>{copy.dictationNoteNoAccessibility(locale)}</Notice>}
      <RowGroup title={copy.dictationGroupGlobal(locale)}>
        <SwitchRow preferences={preferences} name="dictation.global" title={copy.dictationAnyApp(locale)} detail={(platform.permissions ? copy.dictationAnyAppDetail : copy.dictationAnyAppCopies)(locale, { shortcut })} />
        <GlobalKeyRow {...props} name="dictation.shortcut" title={copy.dictationShortcutTitle(locale)} detail={copy.dictationShortcutAnyApp(locale)} />
        {platform.heldKeys && <SegmentedRow preferences={preferences} name="dictation.activation" disabled={chosen['dictation.global'] === false} title={copy.dictationActivationTitle(locale)} detail={copy.dictationActivationDetail(locale)} choices={choicesOf({ toggle: copy.dictationActivationToggle(locale), hold: copy.dictationActivationHold(locale) })} />}
      </RowGroup>
      <WidgetGroup {...props} />
    </>
  );
}

const sounds = ['Tink', 'Pop', 'Glass'] as const;
export function SoundsScreen({ preferences, sounds: player }: SettingsProps) {
  const chosen = usePreferences(preferences);
  const row = (which: 'start' | 'end', title: string, detail: string) => (
    <Row title={title} detail={detail}>
      <ChoiceSelect label={title} disabled={chosen[`dictation.sound.${which}.on`] === false} value={chosen[`dictation.sound.${which}`]} choices={sounds.map((name) => ({ value: name, words: name }))} choose={(name) => preferences.set(`dictation.sound.${which}`, name)} />
      <Button variant="ghost" size="icon-sm" aria-label={copy.dictationPlay(locale, { title })} disabled={player === undefined} onClick={() => player?.try(which)}><PlayIcon className="fill-current" /></Button>
      <Switch aria-label={title} checked={chosen[`dictation.sound.${which}.on`]} onCheckedChange={(on) => preferences.set(`dictation.sound.${which}.on`, on)} />
    </Row>
  );
  return (
    <RowGroup title={copy.dictationGroupSounds(locale)} note={copy.dictationSoundsFooter(locale)}>
      {row('start', copy.dictationStartSound(locale), copy.dictationStartSoundDetail(locale))}
      {row('end', copy.dictationEndSound(locale), copy.dictationEndSoundDetail(locale))}
      <SliderRow preferences={preferences} name="dictation.sound.volume" title={copy.dictationVolume(locale)} detail={copy.dictationVolumeDetail(locale)} min={0} max={100} words={(volume) => `${volume}%`} said={() => player?.try('start')} />
    </RowGroup>
  );
}
