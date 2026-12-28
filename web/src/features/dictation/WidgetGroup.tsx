import type { ReactNode } from 'react';
import { MicIcon } from '@/components/icons';
import { Row, RowGroup } from '@/components/Rows';
import { Segmented } from '@/components/Segmented';
import { ToggleGroup, ToggleGroupItem } from '@/components/ui/toggle-group';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { comboWords, globalComboOf } from '../../core/preferences/global-keys.ts';
import { WidgetBox, WidgetSurface } from '../floating/WidgetBox.tsx';
import { Preview } from '../settings/Preview.tsx';
import { SwitchRow, usePreferences } from '../settings/preference-rows.tsx';
import type { SettingsProps } from '../settings/settings-props.ts';

const locale = navigator.language;
const lines = { small: 2, medium: 3, large: 4 };
const styleTitle = (which: 'pill' | 'small' | 'medium' | 'large') => copy.dictationWidgetStyleTitle(locale, { which });
const themeTitle = (which: 'accent' | 'black' | 'glassDark' | 'clear' | 'glow') => copy.dictationWidgetThemeTitle(locale, { which });

/** How a dictation looks over the other apps, and where it opens. */
export function WidgetGroup({ preferences, platform }: Pick<SettingsProps, 'preferences' | 'platform'>) {
  const chosen = usePreferences(preferences);
  const { 'dictation.widget.style': style, 'dictation.widget.theme': theme, 'dictation.widget.preview': showsText, 'dictation.widget.spot': spot } = chosen;
  const isOff = (chosen['dictation.enabled'] && chosen['dictation.global']) === false;
  const isPill = style === 'pill';
  const combo = globalComboOf(chosen['dictation.shortcut']);
  const group = (
    <RowGroup title={copy.dictationGroupWidget(locale)}>
      <Row title={copy.dictationWidgetStyle(locale)} detail={copy.dictationWidgetStyleDetail(locale)} below={
        <Drawings label={copy.dictationWidgetStyle(locale)} value={style} choices={['pill', 'small', 'medium', 'large']} words={styleTitle} choose={(next) => preferences.set('dictation.widget.style', next)} draw={(one) => <span className="grid h-11 place-items-center">{one === 'pill' ? <span className="h-4.5 w-9 rounded-full bg-primary/75" /> : <span className="flex w-18 flex-col gap-1 rounded-md bg-primary/75 p-2">{Array.from({ length: lines[one] }, (_, at) => <span key={at} className="h-0.75 rounded-full bg-white/60" />)}</span>}</span>} />
      } />
      <Row title={copy.dictationWidgetTheme(locale)} detail={copy.dictationWidgetThemeDetail(locale)} below={
        <Drawings label={copy.dictationWidgetTheme(locale)} value={theme} choices={['accent', 'black', 'glassDark', 'clear', 'glow']} words={themeTitle} choose={(next) => preferences.set('dictation.widget.theme', next)} draw={(one) => <span className="grid h-11 place-items-center rounded-md bg-linear-to-br from-pink-500/70 via-orange-400/70 to-teal-500/70"><WidgetSurface theme={one} className="grid h-5.5 w-8.5 place-items-center rounded-md [&_svg]:size-3.5"><MicIcon /></WidgetSurface></span>} />
      } />
      <SwitchRow preferences={preferences} name="dictation.widget.preview" disabled={isPill} title={copy.dictationLiveText(locale)} detail={isPill ? copy.dictationLiveTextPill(locale) : copy.dictationLiveTextDetail(locale)} />
      <Row title={copy.dictationPosition(locale)} detail={copy.dictationPositionDetail(locale)}>
        <Segmented label={copy.dictationPositionName(locale)} value={spot ? 'custom' : chosen['dictation.widget.position']} choices={[{ value: 'top', words: copy.dictationPositionTop(locale) }, { value: 'bottom', words: copy.dictationPositionBottom(locale) }, ...(spot ? [{ value: 'custom', words: copy.dictationPositionCustom(locale) }] : [])]} choose={(place) => {
          if (place === 'custom') return;
          preferences.set('dictation.widget.position', place as 'top' | 'bottom');
          preferences.set('dictation.widget.spot', undefined);
        }} />
      </Row>
      <Preview>
        <div role="img" aria-label={copy.dictationWidgetPreviewLabel(locale, { style: styleTitle(style), theme: themeTitle(theme) })} className="max-w-full">
          <WidgetBox style={style} theme={theme} text={showsText ? copy.dictationWidgetPreviewSample(locale) : undefined}>
            {isPill ? <span className="px-2 py-1 [&_svg]:size-4"><MicIcon /></span> : <><span className="flex-1 px-2 tabular-nums">0:12</span>{combo && <span className="px-2">{(chosen['dictation.activation'] === 'hold' ? copy.dictationHintHold : copy.dictationHintToggle)(locale, { shortcut: comboWords(combo, platform.mac) })}</span>}</>}
          </WidgetBox>
        </div>
      </Preview>
    </RowGroup>
  );
  return isOff ? <div inert className="opacity-40">{group}</div> : group;
}

type DrawingsProps<Value extends string> = { label: string; value: Value; choices: Value[]; words(value: Value): string; draw(value: Value): ReactNode; choose(value: Value): void };
/** Choices that are seen before they are chosen, each with its name under its drawing. */
const Drawings = <Value extends string>({ label, value, choices, words, draw, choose }: DrawingsProps<Value>) => (
  <ToggleGroup aria-label={label} spacing={2.5} className="flex w-full flex-wrap" value={[value]} onValueChange={([next]) => {
    const picked = choices.find((one) => one === next);
    if (picked) choose(picked);
  }}>
    {choices.map((one) => <ToggleGroupItem key={one} value={one} className="h-auto min-w-24 flex-1 flex-col items-stretch gap-2 rounded-lg! bg-foreground/6 px-1.5 py-2.5 text-xs ring-primary aria-pressed:bg-primary/15 aria-pressed:ring-[1.5px]">{draw(one)}<span className="truncate text-center">{words(one)}</span></ToggleGroupItem>)}
  </ToggleGroup>
);
