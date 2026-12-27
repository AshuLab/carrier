import { AudioLinesIcon, BarChart3Icon, GlobeIcon, HistoryIcon, SparklesIcon, Volume2Icon } from '@/components/icons';
import { useSyncExternalStore } from 'react';
import { LinkRow } from '@/components/LinkRow';
import { Row, RowGroup } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import { Switch } from '@/components/ui/switch';
import * as copy from '../../core/copy/copy.generated.ts';
import { figures } from '../../core/dictation/statistics.ts';
import { comboWords, globalComboOf } from '../../core/preferences/global-keys.ts';
import { usePreferences } from '../settings/preference-rows.tsx';
import type { SettingsProps } from '../settings/settings-props.ts';
import { useResource } from '../useResource.ts';
import { CleanupScreen } from './CleanupScreen.tsx';
import { GlobalScreen, SoundsScreen } from './GlobalScreen.tsx';
import { HistoryScreen } from './HistoryScreen.tsx';
import { RecognitionScreen } from './RecognitionScreen.tsx';
import { StatisticsScreen } from './StatisticsScreen.tsx';
import { serverNames } from './words.ts';

const locale = navigator.language;

/** Settings › Dictation: whether it works, and the screens it opens. */
export function DictationPage(props: SettingsProps) {
  const { inside: [screen], desktop } = props;
  if (screen === 'recognition') return <RecognitionScreen {...props} />;
  if (screen === 'global' && desktop) return <GlobalScreen {...props} desktop={desktop} />;
  if (screen === 'cleanup') return <CleanupScreen {...props} />;
  if (screen === 'sounds') return <SoundsScreen {...props} />;
  if (screen === 'history') return <HistoryScreen {...props} />;
  if (screen === 'statistics') return <StatisticsScreen {...props} />;
  return <FirstScreen {...props} />;
}

function FirstScreen({ preferences, platform, desktop, dictation, models, open }: SettingsProps) {
  const chosen = usePreferences(preferences);
  const { value } = useResource(dictation.kept);
  const { models: all } = useResource(models);
  const missing = useSyncExternalStore(dictation.subscribeMissing, dictation.missing);
  const model = all?.find(({ id }) => id === models.chosen(locale.slice(0, 2)).dictation);
  const isOn = chosen['dictation.enabled'];
  const name = model?.name;
  const month = figures(value?.counts ?? [], 30, new Date()).total.dictations;
  const combo = globalComboOf(chosen['dictation.shortcut']);
  const server = chosen['dictation.cleanup.server'];
  const off = copy.dictationOff(locale);
  const count = value === undefined ? copy.dictationReading(locale) : undefined;
  const screenDetail = (which: 'recognition' | 'cleanup' | 'sounds' | 'history' | 'statistics' | 'global') => ({ title: copy.dictationScreenTitle(locale, { which }), detail: copy.dictationScreenDetail(locale, { which }) });
  return (
    <>
      <RowGroup>
        <Row htmlFor="dictation-on" title={copy.dictationSwitch(locale)} detail={isOn ? (missing === 'noModel' ? copy.dictationStateNotOnDisk(locale) : copy.dictationReadyTitle(locale, { attention: 0 })) : copy.dictationNoteOff(locale)}>
          {isOn && missing === 'noModel' && <Badge variant="destructive">{copy.dictationReadyBlocked(locale)}</Badge>}
          <Switch id="dictation-on" checked={isOn} onCheckedChange={(on) => preferences.set('dictation.enabled', on)} />
        </Row>
      </RowGroup>
      <RowGroup title={copy.dictationGroupSetUp(locale)}>
        <LinkRow icon={<AudioLinesIcon />} {...screenDetail('recognition')} value={name ?? (all && copy.dictationStateNotOnDisk(locale))} open={() => open('dictation/recognition')} />
        {desktop && <LinkRow icon={<GlobeIcon />} {...screenDetail('global')} value={chosen['dictation.global'] && combo ? comboWords(combo, platform.mac) : off} open={() => open('dictation/global')} />}
        <LinkRow icon={<SparklesIcon />} {...screenDetail('cleanup')} value={chosen['dictation.cleanup.enabled'] ? (server ? copy.dictationSummaryCleanupOn(locale, { server: serverNames[server] }) : copy.dictationSummaryCleanupNoServer(locale)) : off} open={() => open('dictation/cleanup')} />
        {desktop && <LinkRow icon={<Volume2Icon />} {...screenDetail('sounds')} value={copy.dictationSummarySounds(locale, { start: chosen['dictation.sound.start.on'] ? chosen['dictation.sound.start'] : off, end: chosen['dictation.sound.end.on'] ? chosen['dictation.sound.end'] : off, volume: chosen['dictation.sound.volume'] })} open={() => open('dictation/sounds')} />}
      </RowGroup>
      <RowGroup title={copy.dictationGroupYours(locale)}>
        <LinkRow icon={<HistoryIcon />} {...screenDetail('history')} value={count ?? copy.dictationCount(locale, { count: value!.entries.length })} open={() => open('dictation/history')} />
        <LinkRow icon={<BarChart3Icon />} {...screenDetail('statistics')} value={count ?? copy.dictationSummaryMonth(locale, { count: month })} open={() => open('dictation/statistics')} />
      </RowGroup>
    </>
  );
}
