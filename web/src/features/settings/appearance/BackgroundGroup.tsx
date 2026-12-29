import { useRef } from 'react';
import { Row, RowGroup } from '@/components/Rows';
import { XIcon } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { Label } from '@/components/ui/label';
import { RadioGroup, RadioGroupItem } from '@/components/ui/radio-group';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { presetsOf, ranges, type Preset } from '../../../core/preferences/background.ts';
import type { Background, PictureRefused } from '../../../core/preferences/background-store.ts';
import type { PreferencesStore } from '../../../../../src/client/preferences/preferences.ts';
import { useBackground } from '../../look/useBackground.ts';
import { SliderRow } from '../preference-rows.tsx';

const locale = navigator.language;
const MOST_MEGABYTES = 40;
const percent = (share: number) => Math.round(share * 100);
const why = ({ why: kind, message }: PictureRefused) => ({
  unreadable: copy.appearanceBackgroundUnreadable(locale), tooLarge: copy.appearanceBackgroundTooLarge(locale, { megabytes: MOST_MEGABYTES }),
  notAnImage: copy.appearanceBackgroundNotAnImage(locale), notSaved: copy.appearanceBackgroundNotSaved(locale, { reason: message }),
}[kind]);
const NONE = 'none';

export function BackgroundGroup({ preferences, background }: { preferences: PreferencesStore; background: Background }) {
  const { shown, refused, scheme, look, isReduced } = useBackground(background, preferences);
  const file = useRef<HTMLInputElement>(null);
  const none = shown === undefined;
  const presets = presetsOf(scheme);
  const isPreset = presets.some((name) => name === shown?.name);
  const blurDetail = copy.appearanceBackgroundBlurDetail(locale);
  const veilDetail = copy.appearanceBackgroundVeilDetail(locale);
  return (
    <RowGroup title={copy.appearanceBackground(locale)} note={none ? copy.appearanceBackgroundNeeded(locale) : isReduced && copy.appearanceBackgroundHidden(locale)}>
      <Row title={copy.appearanceBackgroundImage(locale)} detail={copy.appearanceBackgroundImageDetail(locale)} problem={refused && why(refused)}>
        <input ref={file} type="file" accept="image/*" hidden onChange={({ target }) => {
          const [picked] = target.files ?? [];
          if (picked) void background.chooseFile(picked);
          target.value = ''; // the same one can be picked again
        }} />
        <Button variant="secondary" size="sm" onClick={() => file.current?.click()}>{copy.appearanceBackgroundChoose(locale)}</Button>
        <Button variant="secondary" size="sm" disabled={none || isPreset} onClick={background.remove}>{copy.appearanceBackgroundRemove(locale)}</Button>
      </Row>
      <Row title={copy.appearanceBackgroundPresets(locale)} detail={copy.appearanceBackgroundPresetsDetail(locale)} below={
        <RadioGroup aria-label={copy.appearanceBackgroundPresets(locale)} className="grid-cols-4 gap-1 @2xl:grid-cols-7" value={none ? NONE : isPreset ? shown.name : ''} onValueChange={(next: string) => (next === NONE ? background.remove() : background.choosePreset(next as Preset))}>
          <PresetTile value={NONE} words={copy.appearanceBackgroundNone(locale)} />
          {presets.map((name) => <PresetTile key={name} value={name} words={copy.appearanceBackgroundPresetName(locale, { which: name })} source={background.sourceOf(name)} />)}
        </RadioGroup>
      } />
      <SliderRow preferences={preferences} name="appearance.background.blur" disabled={none} title={copy.appearanceBackgroundBlur(locale)} detail={look.least.blur > 0 ? copy.appearanceBackgroundFloorBlur(locale, { detail: blurDetail, points: look.least.blur }) : blurDetail} min={look.least.blur} max={ranges.blur[1]} words={(points) => `${points} pt`} />
      <SliderRow preferences={preferences} name="appearance.background.veil" disabled={none} title={copy.appearanceBackgroundVeil(locale)} detail={look.least.veil > 0 ? copy.appearanceBackgroundFloorVeil(locale, { detail: veilDetail, percent: percent(look.least.veil) }) : veilDetail} min={look.least.veil} max={ranges.veil[1]} step={0.01} words={(share) => `${percent(share)}%`} />
      <SliderRow preferences={preferences} name="appearance.background.saturation" disabled={none} title={copy.appearanceBackgroundSaturation(locale)} detail={copy.appearanceBackgroundSaturationDetail(locale)} min={ranges.saturation[0]} max={ranges.saturation[1]} step={0.01} words={(share) => `${percent(share)}%`} />
    </RowGroup>
  );
}

const PresetTile = ({ value, words, source }: { value: string; words: string; source?: string }) => (
  <Label className="relative flex-col items-stretch gap-1.5 rounded-lg p-1 text-xs font-normal hover:bg-muted">
    <RadioGroupItem value={value} className="peer absolute opacity-0" />
    <span className="flex h-14 overflow-hidden rounded-md border bg-background peer-focus-visible:ring-3 peer-focus-visible:ring-ring/50 peer-data-checked:outline-2 peer-data-checked:outline-primary">{source ? <img src={source} alt="" className="size-full object-cover" /> : <XIcon className="m-auto size-4 text-muted-foreground" />}</span>
    <span className="truncate text-center">{words}</span>
  </Label>
);
