import { Row, RowGroup } from '@/components/Rows';
import * as copy from '../../core/copy/copy.generated.ts';
import { AccentChoice, SchemeChoice } from '../look/LookChoices.tsx';
import { ThemeGallery } from '../look/ThemeGallery.tsx';
import { choicesOf, SelectRow, SliderRow, SwitchRow } from './preference-rows.tsx';
import type { SettingsProps } from './settings-props.ts';

const locale = navigator.language;

export function AppearancePage({ preferences }: SettingsProps) {
  return (
    <>
      <RowGroup title={copy.appearanceTheme(locale)}>
        <ThemeGallery preferences={preferences} />
        <Row title={copy.appearanceColorScheme(locale)} detail={copy.appearanceColorSchemeDetail(locale)}><SchemeChoice preferences={preferences} /></Row>
        <Row title={copy.appearanceAccent(locale)} detail={copy.appearanceAccentDetail(locale)}><AccentChoice preferences={preferences} /></Row>
        <SelectRow preferences={preferences} name="appearance.tint" title={copy.appearanceTint(locale)} detail={copy.appearanceTintDetail(locale)} choices={choicesOf({ off: copy.choiceTintOff(locale), subtle: copy.choiceTintSubtle(locale), strong: copy.choiceTintStrong(locale) })} />
      </RowGroup>
      <RowGroup title={copy.appearanceInterface(locale)}>
        <SliderRow preferences={preferences} name="appearance.textSize" title={copy.appearanceTextSize(locale)} detail={copy.appearanceTextSizeDetail(locale)} min={90} max={130} step={5} words={(size) => `${size}%`} />
        <SelectRow preferences={preferences} name="appearance.density" title={copy.appearanceDensity(locale)} detail={copy.appearanceDensityDetail(locale)} choices={choicesOf({ compact: copy.choiceDensityCompact(locale), comfortable: copy.choiceDensityComfortable(locale) })} />
      </RowGroup>
      <RowGroup title={copy.appearanceCode(locale)}>
        <SliderRow preferences={preferences} name="appearance.mono.size" title={copy.appearanceSize(locale)} detail={copy.appearanceSizeDetail(locale)} min={11} max={20} words={(size) => `${size} pt`} />
        <SelectRow preferences={preferences} name="appearance.mono.lineHeight" title={copy.appearanceLineHeight(locale)} detail={copy.appearanceLineHeightDetail(locale)} choices={choicesOf({ tight: copy.choiceHeightTight(locale), normal: copy.choiceHeightNormal(locale), loose: copy.choiceHeightLoose(locale) })} />
        <SwitchRow preferences={preferences} name="appearance.mono.wrap" title={copy.appearanceWrap(locale)} detail={copy.appearanceWrapDetail(locale)} />
        <SwitchRow preferences={preferences} name="appearance.mono.lineNumbers" title={copy.appearanceLineNumbers(locale)} detail={copy.appearanceLineNumbersDetail(locale)} />
      </RowGroup>
    </>
  );
}
