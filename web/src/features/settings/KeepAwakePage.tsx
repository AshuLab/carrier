import { useSyncExternalStore } from 'react';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { awakeLengths, graceLengths } from '../../core/keep-awake/rules.ts';
import { batteryWords, graceWords, lengthWords, statusWords, toggleWords } from '../../core/keep-awake/words.ts';
import { GlobalKeyRow } from './GlobalKeyRow.tsx';
import { SelectRow, SwitchRow, usePreferences } from './preference-rows.tsx';
import type { SettingsProps } from './settings-props.ts';

const locale = navigator.language;

export function KeepAwakePage(props: SettingsProps & { desktop: NonNullable<SettingsProps['desktop']> }) {
  const { preferences, desktop: { awake } } = props;
  const chosen = usePreferences(preferences);
  const { decision, now } = useSyncExternalStore(awake.subscribe, awake.state);
  return (
    <>
      <RowGroup title={copy.awakeGroupNow(locale)}>
        <Row title={<span role="status">{statusWords(decision, chosen, now, locale)}</span>} detail={copy.awakeStatusDetail(locale)}><Button size="sm" variant="secondary" onClick={awake.toggle}>{toggleWords(decision, chosen, locale)}</Button></Row>
      </RowGroup>
      <RowGroup title={copy.awakeGroupByHand(locale)}>
        <SelectRow preferences={preferences} name="awake.minutes" title={copy.awakeRowLength(locale)} detail={copy.awakeRowLengthDetail(locale)} choices={awakeLengths.map((minutes) => ({ value: minutes, words: lengthWords(minutes, locale) }))} />
        <GlobalKeyRow {...props} name="awake.shortcut" title={copy.awakeRowShortcut(locale)} detail={copy.awakeRowShortcutDetail(locale)} />
      </RowGroup>
      <RowGroup title={copy.awakeGroupAgents(locale)}>
        <SwitchRow preferences={preferences} name="awake.agents" title={copy.awakeRowAgents(locale)} detail={copy.awakeRowAgentsDetail(locale)} />
        <SelectRow preferences={preferences} name="awake.grace" disabled={chosen['awake.agents'] === false} title={copy.awakeRowGrace(locale)} detail={copy.awakeRowGraceDetail(locale)} choices={graceLengths.map((minutes) => ({ value: minutes, words: graceWords(minutes, locale) }))} />
      </RowGroup>
      <RowGroup title={copy.awakeGroupBattery(locale)}>
        <SwitchRow preferences={preferences} name="awake.screen" title={copy.awakeRowScreen(locale)} detail={copy.awakeRowScreenDetail(locale)} />
        <SelectRow preferences={preferences} name="awake.battery" title={copy.awakeRowBattery(locale)} detail={copy.awakeRowBatteryDetail(locale)} choices={(['never', 'below30', 'below20', 'below10', 'pluggedIn'] as const).map((rule) => ({ value: rule, words: batteryWords(rule, locale) }))} />
        <SwitchRow preferences={preferences} name="awake.notify" title={copy.awakeRowNotify(locale)} detail={copy.awakeRowNotifyDetail(locale)} />
      </RowGroup>
    </>
  );
}
