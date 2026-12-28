import { useMemo } from 'react';
import { CodeText } from '@/components/CodeText';
import { RowGroup } from '@/components/Rows';
import { CodeBlock, CodeBlockLine } from '@/components/ui/code-block';
import { useHighlightedCode } from '@/hooks/use-highlighted-code';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { PreferencesStore } from '../../../../../src/client/preferences/preferences.ts';
import { SYSTEM_FONT } from '../../../core/preferences/themes.ts';
import { choicesOf, SelectRow, SliderRow, SwitchRow, usePreferences } from '../preference-rows.tsx';
import { codeFonts } from './code-fonts.ts';
import { Preview } from '../Preview.tsx';

const locale = navigator.language;
const sample = `export const total = (lines: number[]): number =>
  // a line that is longer than the room it has, so wrapping and scrolling sideways show: 0123456789 abcdefghij 0123456789
  lines.filter((line) => line !== 0 && line >= 1).reduce((sum, line) => sum + line, 0);`;

export function CodeGroup({ preferences }: { preferences: PreferencesStore }) {
  const fonts = useMemo(codeFonts, []);
  const { 'appearance.mono.family': family } = usePreferences(preferences);
  const isInstalled = fonts.includes(family);
  const lines = useHighlightedCode(sample, 'ts');
  const choices = [SYSTEM_FONT, ...fonts, ...(isInstalled || family === SYSTEM_FONT ? [] : [family])];
  return (
    <RowGroup title={copy.appearanceCode(locale)}>
      <SelectRow preferences={preferences} name="appearance.mono.family" title={copy.appearanceFont(locale)} detail={copy.appearanceFontDetail(locale)} choices={choices.map((value) => ({ value, words: value }))} />
      <SliderRow preferences={preferences} name="appearance.mono.size" title={copy.appearanceSize(locale)} detail={copy.appearanceSizeDetail(locale)} min={11} max={20} words={(size) => `${size} pt`} />
      <SelectRow preferences={preferences} name="appearance.mono.lineHeight" title={copy.appearanceLineHeight(locale)} detail={copy.appearanceLineHeightDetail(locale)} choices={choicesOf({ tight: copy.choiceHeightTight(locale), normal: copy.choiceHeightNormal(locale), loose: copy.choiceHeightLoose(locale) })} />
      <SwitchRow preferences={preferences} name="appearance.mono.ligatures" disabled={isInstalled === false} title={copy.appearanceLigatures(locale)} detail={isInstalled ? copy.appearanceLigaturesDetail(locale) : copy.appearanceLigaturesNone(locale)} />
      <SwitchRow preferences={preferences} name="appearance.mono.wrap" title={copy.appearanceWrap(locale)} detail={copy.appearanceWrapDetail(locale)} />
      <SwitchRow preferences={preferences} name="appearance.mono.lineNumbers" title={copy.appearanceLineNumbers(locale)} detail={copy.appearanceLineNumbersDetail(locale)} />
      <Preview><CodeBlock className="bg-background"><CodeText>{lines.map((line, at) => <CodeBlockLine key={at}>{line}</CodeBlockLine>)}</CodeText></CodeBlock></Preview>
    </RowGroup>
  );
}
