import { useSyncExternalStore } from 'react';
import { Notice } from '@/components/Notice';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { LinkRow } from '@/components/LinkRow';
import { Row, RowGroup } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import { callLog } from '../../core/call/log.ts';
import { callAgents } from '../../core/call/operator.ts';
import { callLanguages } from '../../core/call/language.ts';
import { callVoiceModel } from '../../core/audio/models.ts';
import { LOCAL } from '../../core/app/hosts.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { CallHistoryScreen } from '../call/CallHistoryScreen.tsx';
import { useResource } from '../useResource.ts';
import { GlobalKeyRow } from './GlobalKeyRow.tsx';
import { ModelList } from './ModelList.tsx';
import { languageName } from './model-words.ts';
import { SelectRow, SwitchRow, usePreferences } from './preference-rows.tsx';
import type { SettingsProps } from './settings-props.ts';
import { useAgentOptions } from './useAgentOptions.ts';

const locale = navigator.language;

export function CallsPage(props: SettingsProps) {
  if (props.inside[0] === 'history') return <CallHistoryScreen {...props} />;
  return props.inside[0] === 'voice' ? <VoiceAndModels {...props} /> : <FirstScreen {...props} />;
}

function FirstScreen(props: SettingsProps) {
  const { preferences, hosts, desktop, open, calls } = props;
  const chosen = usePreferences(preferences);
  const host = hosts.find(LOCAL)!;
  const agents = callAgents(useSyncExternalStore(host.catalog.subscribe, host.catalog.state));
  const log = callLog(useSyncExternalStore(host.sessions.subscribe, host.sessions.state));
  const agent = agents.find(({ name }) => name === chosen['call.provider']) ?? agents[0];
  const models = useAgentOptions(host.connection, agent?.name).find(({ id }) => id === 'model')?.values ?? [];
  const chooseAgent = (name: string) => {
    preferences.set('call.provider', name);
    preferences.set('call.model', undefined); // a model is of its agent
  };
  return (
    <>
      {agents.length === 0 && <Notice>{copy.callsNoProviderNotice(locale)}</Notice>}
      <RowGroup title={copy.callsGroupBrain(locale)} note={copy.callsBrainFooter(locale)}>
        <Row title={copy.callsProvider(locale)} detail={copy.callsProviderDetail(locale)}><ChoiceSelect label={copy.callsProvider(locale)} value={agent?.name} disabled={agents.length === 0} choices={agents.map(({ name }) => ({ value: name, words: name }))} choose={chooseAgent} /></Row>
        <Row title={copy.callsModel(locale)} detail={copy.callsModelDetail(locale)}><ChoiceSelect label={copy.callsModel(locale)} value={chosen['call.model']} choices={[{ value: '', words: copy.callsAutomatic(locale) }, ...models.map(({ id, label }) => ({ value: id, words: label }))]} choose={(model) => preferences.set('call.model', model)} /></Row>
      </RowGroup>
      <RowGroup>
        <LinkRow title={copy.callsVoiceAndModels(locale)} detail={copy.callsVoiceAndModelsDetail(locale)} value={languageName(calls.language())} open={() => open('calls/voice')} />
        <LinkRow title={copy.callsHistory(locale)} detail={copy.callsHistoryDetail(locale)} value={log.length === 0 ? copy.callsNoneYet(locale) : copy.callsCount(locale, { count: log.length })} open={() => open('calls/history')} />
        <SwitchRow preferences={preferences} name="call.messageBox" title={copy.callsMessageBox(locale)} detail={copy.callsMessageBoxDetail(locale)} />
      </RowGroup>
      {desktop && (
        <>
          <RowGroup title={copy.callsGroupShortcuts(locale)} note={copy.callsShortcutsFooter(locale)}>
            <GlobalKeyRow {...props} desktop={desktop} name="call.shortcut.call" title={copy.callsCall(locale)} detail={copy.callsShortcutCallDetail(locale)} />
            <GlobalKeyRow {...props} desktop={desktop} name="call.shortcut.mute" title={copy.callsShortcutMute(locale)} detail={copy.callsShortcutMuteDetail(locale)} />
            <GlobalKeyRow {...props} desktop={desktop} name="call.shortcut.hangUp" title={copy.callsHangUp(locale)} detail={copy.callsShortcutHangUpDetail(locale)} />
          </RowGroup>
          <RowGroup title={copy.callsGroupWidget(locale)} note={copy.callsWidgetFooter(locale)}>
            <SwitchRow preferences={preferences} name="call.widget.shown" title={copy.callsWidgetShown(locale)} detail={copy.callsWidgetShownDetail(locale)} />
            <SwitchRow preferences={preferences} name="call.widget.text" disabled={chosen['call.widget.shown'] === false} title={copy.callsWidgetText(locale)} detail={copy.callsWidgetTextDetail(locale)} />
            <Row title={copy.callsWidgetPlace(locale)} detail={copy.callsWidgetPlaceDetail(locale)}>
              <ChoiceSelect label={copy.callsWidgetPlace(locale)} disabled={chosen['call.widget.shown'] === false} value={chosen['call.widget.position']} choices={(['topLeft', 'topRight', 'bottomLeft', 'bottomRight'] as const).map((which) => ({ value: which, words: copy.callsWidgetPosition(locale, { which: which === 'bottomRight' ? 'other' : which }) }))} choose={(place) => {
                preferences.set('call.widget.position', place);
                preferences.set('call.widget.spot', undefined); // where it was dragged to
              }} />
            </Row>
          </RowGroup>
        </>
      )}
    </>
  );
}

function VoiceAndModels({ preferences, models, calls }: SettingsProps) {
  const chosen = usePreferences(preferences);
  const { models: all = [] } = useResource(models);
  const language = calls.language();
  const speaking = callVoiceModel(all, chosen['call.voiceModel'], language);
  const voices = speaking?.voices ?? [];
  const deleteWords = (size: string) => copy.callsDeleteModelMessage(locale, { size });
  return (
    <>
      <RowGroup title={copy.callsVoice(locale)} note={copy.callsLanguageFooter(locale)}>
        <SelectRow preferences={preferences} name="call.language" title={copy.callsLanguage(locale)} detail={copy.callsLanguageDetail(locale)} choices={[{ value: '', words: `${copy.callsAutomatic(locale)} (${languageName(language)})` }, ...callLanguages.map((code) => ({ value: code as string, words: languageName(code) }))]} />
        <Row title={copy.callsVoice(locale)} detail={speaking?.name}>
          <ChoiceSelect label={copy.callsVoice(locale)} disabled={voices.length === 0} value={voices.find(({ id }) => id === chosen['call.voice'])?.id ?? voices[0]?.id} choices={voices.map(({ id, name, female }) => ({ value: id, words: `${name} · ${copy.callsVoiceKind(locale, { kind: female ? 'female' : 'other' })}` }))} choose={(voice) => preferences.set('call.voice', voice)} />
        </Row>
      </RowGroup>
      <ModelList audio={models} title={copy.callsVoiceModel(locale)} note={copy.callsVoiceModelFooter(locale)} use="callVoice" language={language} shows={(model) => model.does === 'speaks' && model.languages.includes(language)} detail={(model) => model.does === 'speaks' && <Badge variant="outline">{copy.callsVoiceCount(locale, { count: model.voices.length })}</Badge>} deleteWords={deleteWords} />
      <ModelList audio={models} title={copy.callsListeningModel(locale)} note={copy.callsListeningModelFooter(locale)} use="callEar" language={language} shows={(model) => model.does === 'hears' && model.inCalls && model.languages.includes(language)} detail={() => null} deleteWords={(size) => copy.callsDeleteSharedMessage(locale, { size })} />
    </>
  );
}
