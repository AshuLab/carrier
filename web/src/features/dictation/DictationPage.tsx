import { AudioLinesIcon, BarChart3Icon, BellIcon, GlobeIcon, HistoryIcon, MicIcon, SparklesIcon } from '@/components/icons';
import type { ReactNode } from 'react';
import { LinkRow } from '@/components/LinkRow';
import { RowGroup } from '@/components/Rows';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { figures } from '../../core/dictation/statistics.ts';
import { comboWords, globalComboOf } from '../../core/preferences/global-keys.ts';
import { languageName } from '../settings/model-words.ts';
import { usePreferences } from '../settings/preference-rows.tsx';
import { useScreenTitle } from '../settings/screen-title.ts';
import type { SettingsProps } from '../settings/settings-props.ts';
import { useResource } from '../useResource.ts';
import { CleanupScreen } from './CleanupScreen.tsx';
import { DictationStatus } from './DictationStatus.tsx';
import { GlobalScreen, SoundsScreen } from './GlobalScreen.tsx';
import { HistoryScreen } from './HistoryScreen.tsx';
import { RecognitionScreen } from './RecognitionScreen.tsx';
import { StatisticsScreen } from './StatisticsScreen.tsx';
import { WhileOn } from './WhileOn.tsx';
import { serverNames } from './words.ts';

const locale = navigator.language;

type Screen = 'recognition' | 'global' | 'cleanup' | 'sounds' | 'history' | 'statistics';
const screens: Record<Screen, (props: SettingsProps) => ReactNode> = {
  recognition: (props) => <WhileOn {...props}><RecognitionScreen {...props} /></WhileOn>,
  global: (props) => props.desktop && <WhileOn {...props}><GlobalScreen {...props} desktop={props.desktop} /></WhileOn>,
  cleanup: (props) => <WhileOn {...props}><CleanupScreen {...props} /></WhileOn>,
  sounds: (props) => <WhileOn {...props}><SoundsScreen {...props} /></WhileOn>,
  history: (props) => <HistoryScreen {...props} />,
  statistics: (props) => <StatisticsScreen {...props} />,
};
const isScreen = (name: string | undefined): name is Screen => name !== undefined && Object.hasOwn(screens, name);

/** Settings › Dictation: whether it works, and the screens it opens. */
export function DictationPage(props: SettingsProps) {
  const { inside: [name] } = props;
  return isScreen(name) ? <InsideScreen {...props} which={name} /> : <FirstScreen {...props} />;
}

function InsideScreen({ which, ...props }: SettingsProps & { which: Screen }) {
  useScreenTitle(copy.dictationScreenTitle(locale, { which }), useSummaries(props).says[which]);
  return screens[which](props);
}

const off = copy.dictationOff(locale);

/** What each screen holds, in a few words: at the end of its row, and under its title. */
function useSummaries({ preferences, platform, dictation, models }: SettingsProps) {
  const chosen = usePreferences(preferences);
  const { value } = useResource(dictation.kept);
  const { models: all } = useResource(models);
  const model = all?.find(({ id }) => id === models.chosen(locale.slice(0, 2)).dictation);
  const month = figures(value?.counts ?? [], 30, new Date()).total.dictations;
  const combo = globalComboOf(chosen['dictation.shortcut']);
  const { 'dictation.language': language, 'dictation.cleanup.server': server, 'dictation.sound.start.on': starts, 'dictation.sound.end.on': ends } = chosen;
  const says: Record<Screen, string | undefined> = {
    recognition: model ? `${model.name} · ${language ? languageName(language) : copy.dictationLanguageAutomatic(locale)}` : all && copy.dictationStateNotOnDisk(locale),
    global: chosen['dictation.enabled'] && chosen['dictation.global'] && combo ? copy.dictationSummaryGlobal(locale, { shortcut: comboWords(combo, platform.mac), activation: chosen['dictation.activation'] === 'hold' ? copy.dictationActivationHold(locale) : copy.dictationActivationToggle(locale), style: copy.dictationWidgetStyleTitle(locale, { which: chosen['dictation.widget.style'] }) }) : off,
    cleanup: chosen['dictation.cleanup.enabled'] ? (server ? copy.dictationSummaryCleanupOn(locale, { server: serverNames[server] }) : copy.dictationSummaryCleanupNoServer(locale)) : off,
    sounds: starts || ends ? copy.dictationSummarySounds(locale, { start: starts ? chosen['dictation.sound.start'] : '—', end: ends ? chosen['dictation.sound.end'] : '—', volume: chosen['dictation.sound.volume'] }) : off,
    history: value === undefined ? copy.dictationReading(locale) : value.entries.length === 0 ? copy.dictationNoDictationsYet(locale) : copy.dictationCount(locale, { count: value.entries.length }),
    statistics: month === 0 ? copy.dictationNothingYet(locale) : copy.dictationSummaryMonth(locale, { count: month }),
  };
  return { says, model };
}

function FirstScreen(props: SettingsProps) {
  const { desktop, open } = props;
  const { says, model } = useSummaries(props);
  const row = (which: Screen, icon: ReactNode) => <LinkRow key={which} icon={icon} title={copy.dictationScreenTitle(locale, { which })} detail={copy.dictationScreenDetail(locale, { which })} value={says[which]} open={() => open(`dictation/${which}`)} />;
  return (
    <>
      <DictationStatus {...props} model={model} />
      <RowGroup title={copy.dictationGroupSetUp(locale)}>
        {row('recognition', <AudioLinesIcon />)}
        {desktop && row('global', <GlobeIcon />)}
        {row('cleanup', <SparklesIcon />)}
        {desktop && row('sounds', <BellIcon />)}
        <LinkRow icon={<MicIcon />} title={copy.settingsPageAudio(locale)} detail={copy.settingsPageAudioDetail(locale)} open={() => open('audio')} />
      </RowGroup>
      <RowGroup title={copy.dictationGroupYours(locale)}>
        {row('history', <HistoryIcon />)}
        {row('statistics', <BarChart3Icon />)}
      </RowGroup>
    </>
  );
}
