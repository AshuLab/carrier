import { Row, RowGroup } from '@/components/Rows';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { AccentChoice } from '../../look/LookChoices.tsx';
import { schemeNames } from '../../look/look-words.ts';
import { ThemeGallery } from '../../look/ThemeGallery.tsx';
import { choicesOf, SelectRow, SliderRow } from '../preference-rows.tsx';
import type { SettingsProps } from '../settings-props.ts';
import { BackgroundGroup } from './BackgroundGroup.tsx';
import { CodeGroup } from './CodeGroup.tsx';
import { IconsGroup } from './IconsGroup.tsx';
import { LayoutGroup } from './LayoutGroup.tsx';
import { StatesGroup } from './StatesGroup.tsx';
import { TranslucentRow } from './TranslucentRow.tsx';

const locale = navigator.language;

export function AppearancePage({ preferences, background, platform }: SettingsProps) {
  return (
    <>
      <RowGroup title={copy.appearanceTheme(locale)}>
        <ThemeGallery preferences={preferences} />
        <SelectRow preferences={preferences} name="appearance.colorScheme" title={copy.appearanceColorScheme(locale)} detail={copy.appearanceColorSchemeDetail(locale)} choices={choicesOf(schemeNames)} />
        <Row title={copy.appearanceAccent(locale)} detail={copy.appearanceAccentDetail(locale)}><AccentChoice preferences={preferences} /></Row>
        <SelectRow preferences={preferences} name="appearance.tint" title={copy.appearanceTint(locale)} detail={copy.appearanceTintDetail(locale)} choices={choicesOf({ off: copy.choiceTintOff(locale), subtle: copy.choiceTintSubtle(locale), strong: copy.choiceTintStrong(locale) })} />
        {platform.translucency && <TranslucentRow preferences={preferences} />}
      </RowGroup>
      <LayoutGroup preferences={preferences} />
      <BackgroundGroup preferences={preferences} background={background} />
      <RowGroup title={copy.appearanceInterface(locale)}>
        <SliderRow preferences={preferences} name="appearance.textSize" title={copy.appearanceTextSize(locale)} detail={copy.appearanceTextSizeDetail(locale)} min={90} max={130} step={5} words={(size) => `${size}%`} />
        <SelectRow preferences={preferences} name="appearance.density" title={copy.appearanceDensity(locale)} detail={copy.appearanceDensityDetail(locale)} choices={choicesOf({ compact: copy.choiceDensityCompact(locale), comfortable: copy.choiceDensityComfortable(locale) })} />
      </RowGroup>
      <IconsGroup preferences={preferences} />
      <StatesGroup preferences={preferences} />
      <CodeGroup preferences={preferences} />
    </>
  );
}
