import { useEffect, useState } from 'react';
import { Row, RowGroup } from '@/components/Rows';
import { Switch } from '@/components/ui/switch';
import * as copy from '../../core/copy/copy.generated.ts';
import { timeWords } from '../../core/preferences/time.ts';
import { Preview } from './Preview.tsx';
import { choicesOf, SelectRow, SwitchRow, usePreferences } from './preference-rows.tsx';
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
        <Times preferences={preferences} />
      </RowGroup>
    </>
  );
}

const today = (hour: number, minute: number) => new Date().setHours(hour, minute, 0, 0);
/** Three times as they are written now, as if it were 6:00 PM. */
function Times({ preferences }: Pick<SettingsProps, 'preferences'>) {
  const chosen = usePreferences(preferences);
  const times = [today(17, 49), today(15, 40), today(9, 5)];
  return <Preview><div className="grid w-full grid-cols-3 gap-2.5">{times.map((at) => <p key={at} className="rounded-lg bg-foreground/6 py-2.5 text-center text-sm tabular-nums">{timeWords(at, today(18, 0), chosen, locale)}</p>)}</div></Preview>;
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
