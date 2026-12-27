import { MicIcon } from '@/components/icons';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { Row, RowGroup } from '@/components/Rows';
import * as copy from '../../core/copy/copy.generated.ts';
import { comboWords, globalComboOf } from '../../core/preferences/global-keys.ts';
import { WidgetBox } from '../floating/WidgetBox.tsx';
import { choicesOf, SegmentedRow, SelectRow, SwitchRow, usePreferences } from '../settings/preference-rows.tsx';
import type { SettingsProps } from '../settings/settings-props.ts';

const locale = navigator.language;
const styleTitle = (which: 'pill' | 'small' | 'medium' | 'large') => copy.dictationWidgetStyleTitle(locale, { which });
const themeTitle = (which: 'accent' | 'black' | 'glassDark' | 'clear' | 'glow') => copy.dictationWidgetThemeTitle(locale, { which });

/** How a dictation looks over the other apps, and where it opens. */
export function WidgetGroup({ preferences, platform }: Pick<SettingsProps, 'preferences' | 'platform'>) {
  const chosen = usePreferences(preferences);
  const { 'dictation.widget.style': style, 'dictation.widget.theme': theme, 'dictation.widget.preview': showsText, 'dictation.widget.spot': spot } = chosen;
  const isOff = (chosen['dictation.enabled'] && chosen['dictation.global']) === false;
  const isPill = style === 'pill';
  const combo = globalComboOf(chosen['dictation.shortcut']);
  return (
    <RowGroup title={copy.dictationGroupWidget(locale)}>
      <SegmentedRow preferences={preferences} name="dictation.widget.style" title={copy.dictationWidgetStyle(locale)} detail={copy.dictationWidgetStyleDetail(locale)} choices={choicesOf({ pill: styleTitle('pill'), small: styleTitle('small'), medium: styleTitle('medium'), large: styleTitle('large') })} />
      <SelectRow preferences={preferences} name="dictation.widget.theme" title={copy.dictationWidgetTheme(locale)} detail={copy.dictationWidgetThemeDetail(locale)} choices={choicesOf({ accent: themeTitle('accent'), black: themeTitle('black'), glassDark: themeTitle('glassDark'), clear: themeTitle('clear'), glow: themeTitle('glow') })} />
      <SwitchRow preferences={preferences} name="dictation.widget.preview" disabled={isOff || isPill} title={copy.dictationLiveText(locale)} detail={isPill ? copy.dictationLiveTextPill(locale) : copy.dictationLiveTextDetail(locale)} />
      <Row title={copy.dictationPosition(locale)} detail={copy.dictationPositionDetail(locale)}>
        <ChoiceSelect label={copy.dictationPositionName(locale)} disabled={isOff} value={spot ? 'custom' : chosen['dictation.widget.position']} choices={[{ value: 'top', words: copy.dictationPositionTop(locale) }, { value: 'bottom', words: copy.dictationPositionBottom(locale) }, ...(spot ? [{ value: 'custom', words: copy.dictationPositionCustom(locale) }] : [])]} choose={(place) => {
          if (place === 'custom') return;
          preferences.set('dictation.widget.position', place as 'top' | 'bottom');
          preferences.set('dictation.widget.spot', undefined);
        }} />
      </Row>
      <div role="img" aria-label={copy.dictationWidgetPreviewLabel(locale, { style: styleTitle(style), theme: themeTitle(theme) })} className="flex justify-center bg-linear-to-br from-rose-300 via-amber-200 to-teal-300 px-4 py-6">
        <WidgetBox style={style} theme={theme} text={showsText ? copy.dictationWidgetPreviewSample(locale) : undefined}>
          <span className="flex items-center gap-1.5 px-2 py-1.5 [&_svg]:size-3.5"><MicIcon />{copy.dictationListening(locale)}</span>
          {isPill === false && combo && <span className="ml-auto px-2">{comboWords(combo, platform.mac)}</span>}
        </WidgetBox>
      </div>
    </RowGroup>
  );
}
