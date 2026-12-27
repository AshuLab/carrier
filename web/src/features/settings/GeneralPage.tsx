import { useEffect, useState } from 'react';
import { Row, RowGroup } from '@/components/Rows';
import { Switch } from '@/components/ui/switch';
import * as copy from '../../core/copy/copy.generated.ts';
import { choicesOf, SelectRow, SwitchRow } from './preference-rows.tsx';
import type { SettingsProps } from './settings-props.ts';

const locale = navigator.language;

export function GeneralPage({ preferences, platform, desktop }: SettingsProps) {
  return (
    <>
      {platform.startAtLogin && desktop && <RowGroup><OpenAtLogin {...desktop.openAtLogin} /></RowGroup>}
      {platform.menuBar && (
        <RowGroup title={copy.generalMenuBar(locale)}>
          <SwitchRow preferences={preferences} name="menu.animate" title={copy.generalAnimate(locale)} detail={copy.generalAnimateDetail(locale)} />
          <SwitchRow preferences={preferences} name="menu.showEpics" title={copy.generalListEpics(locale)} detail={copy.generalListEpicsDetail(locale)} />
        </RowGroup>
      )}
      <RowGroup title={copy.generalDisplay(locale)}>
        <SelectRow preferences={preferences} name="display.timeStyle" title={copy.generalTimeFormat(locale)} detail={copy.generalTimeFormatDetail(locale)} choices={choicesOf({ relative: copy.generalTimeRelative(locale), clock: copy.generalTimeClock(locale) })} />
        <SelectRow preferences={preferences} name="display.clock" title={copy.generalClock(locale)} detail={copy.generalClockDetail(locale)} choices={choicesOf({ system: copy.generalClockSystem(locale), h12: copy.generalClock12(locale), h24: copy.generalClock24(locale) })} />
      </RowGroup>
    </>
  );
}

function OpenAtLogin({ read, set }: { read: () => Promise<boolean>; set: (on: boolean) => void }) {
  const [on, setOn] = useState<boolean>();
  useEffect(() => void read().then(setOn), [read]);
  const change = (next: boolean) => {
    set(next);
    void read().then(setOn); // the system can refuse it
  };
  return <Row htmlFor="open-at-login" title={copy.generalOpenAtLogin(locale)} detail={copy.generalOpenAtLoginDetail(locale)}><Switch id="open-at-login" disabled={on === undefined} checked={on === true} onCheckedChange={change} /></Row>;
}
