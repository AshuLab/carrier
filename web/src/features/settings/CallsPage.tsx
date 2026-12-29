import { useSyncExternalStore } from 'react';
import { Button } from '@/components/ui/button';
import { Notice } from '@/components/Notice';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { LinkRow } from '@/components/LinkRow';
import { Row, RowGroup } from '@/components/Rows';
import { callLog } from '../../../../src/client/call/log.ts';
import { callAgents } from '../../../../src/client/call/operator.ts';
import { callEar, callVoiceModel } from '../../../../src/client/audio/models.ts';
import { LOCAL } from '../../core/app/hosts.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { CallHistoryScreen } from '../call/CallHistoryScreen.tsx';
import { useResource } from '../useResource.ts';
import { CallNeedsNotice } from './CallNeedsNotice.tsx';
import { CallPreview } from './CallPreview.tsx';
import { CallVoiceScreen } from './CallVoiceScreen.tsx';
import { GlobalKeyRow } from './GlobalKeyRow.tsx';
import { languageName } from './model-words.ts';
import { SwitchRow, usePreferences } from './preference-rows.tsx';
import type { SettingsProps } from './settings-props.ts';
import { useAgentOptions } from '../useAgentOptions.ts';

const locale = navigator.language;

export function CallsPage(props: SettingsProps) {
  if (props.inside[0] === 'history') return <CallHistoryScreen {...props} />;
  return props.inside[0] === 'voice' ? <CallVoiceScreen {...props} /> : <FirstScreen {...props} />;
}

function FirstScreen(props: SettingsProps) {
  const { preferences, hosts, desktop, open, calls, models: audio } = props;
  const chosen = usePreferences(preferences);
  const host = hosts.find(LOCAL)!;
  const agents = callAgents(useSyncExternalStore(host.catalog.subscribe, host.catalog.state));
  const log = callLog(useSyncExternalStore(host.sessions.subscribe, host.sessions.state));
  const agent = agents.find(({ name }) => name === chosen['call.provider']) ?? agents[0];
  const models = useAgentOptions(host.connection, agent?.name).find(({ id }) => id === 'model')?.values ?? [];
  const { models: all = [] } = useResource(audio);
  const language = calls.language();
  const speaking = callVoiceModel(all, chosen['call.voiceModel'], language);
  const voice = speaking?.voices.find(({ id }) => id === chosen['call.voice']) ?? speaking?.voices[0];
  const summary = [languageName(language), voice?.name, speaking?.name, callEar(all, chosen['call.listeningModel'], language)?.name].filter(Boolean).join(' · ');
  const chooseAgent = (name: string) => {
    preferences.set('call.provider', name);
    preferences.set('call.model', undefined); // a model is of its agent
  };
  return (
    <>
      {agents.length === 0 ? <Notice action={<Button size="xs" variant="secondary" onClick={() => open('providers')}>{copy.fleetSetupOpenProviders(locale)}</Button>}>{copy.callsNoProviderNotice(locale)}</Notice> : <CallNeedsNotice {...props} />}
      <RowGroup title={copy.callsGroupBrain(locale)} note={copy.callsBrainFooter(locale)}>
        <Row title={copy.callsProvider(locale)} detail={copy.callsProviderDetail(locale)}><ChoiceSelect label={copy.callsProvider(locale)} value={agent?.name} disabled={agents.length === 0} choices={agents.map(({ name }) => ({ value: name, words: name }))} choose={chooseAgent} /></Row>
        <Row title={copy.callsModel(locale)} detail={copy.callsModelDetail(locale)}><ChoiceSelect label={copy.callsModel(locale)} value={chosen['call.model']} choices={[{ value: '', words: copy.callsAutomatic(locale) }, ...models.map(({ id, label }) => ({ value: id, words: label }))]} choose={(model) => preferences.set('call.model', model)} /></Row>
      </RowGroup>
      <RowGroup title={copy.callsVoice(locale)}>
        <LinkRow title={copy.callsVoiceAndModels(locale)} detail={copy.callsVoiceAndModelsDetail(locale)} value={summary} open={() => open('calls/voice')} />
        <LinkRow title={copy.settingsPageAudio(locale)} detail={copy.settingsPageAudioDetail(locale)} open={() => open('audio')} />
      </RowGroup>
      {desktop && (
        <>
          <RowGroup title={copy.callsGroupWidget(locale)} note={copy.callsWidgetFooter(locale)}>
            <SwitchRow preferences={preferences} name="call.widget.shown" title={copy.callsWidgetShown(locale)} detail={copy.callsWidgetShownDetail(locale)} />
            <SwitchRow preferences={preferences} name="call.widget.text" disabled={chosen['call.widget.shown'] === false} title={copy.callsWidgetText(locale)} detail={copy.callsWidgetTextDetail(locale)} />
            <Row title={copy.callsWidgetPlace(locale)} detail={copy.callsWidgetPlaceDetail(locale)}>
              <ChoiceSelect label={copy.callsWidgetPlace(locale)} disabled={chosen['call.widget.shown'] === false} value={chosen['call.widget.spot'] ? undefined : chosen['call.widget.position']} empty={copy.dictationPositionCustom(locale)} choices={(['topLeft', 'topRight', 'bottomLeft', 'bottomRight'] as const).map((which) => ({ value: which, words: copy.callsWidgetPosition(locale, { which: which === 'bottomRight' ? 'other' : which }) }))} choose={(place) => {
                preferences.set('call.widget.position', place);
                preferences.set('call.widget.spot', undefined); // where it was dragged to
              }} />
            </Row>
            <CallPreview shows={chosen['call.widget.shown']} showsWords={chosen['call.widget.text']} />
          </RowGroup>
          <RowGroup title={copy.callsGroupShortcuts(locale)} note={copy.callsShortcutsFooter(locale)}>
            <GlobalKeyRow {...props} desktop={desktop} name="call.shortcut.call" title={copy.callsCall(locale)} detail={copy.callsShortcutCallDetail(locale)} />
            <GlobalKeyRow {...props} desktop={desktop} name="call.shortcut.mute" title={copy.callsShortcutMute(locale)} detail={copy.callsShortcutMuteDetail(locale)} />
            <GlobalKeyRow {...props} desktop={desktop} name="call.shortcut.hangUp" title={copy.callsHangUp(locale)} detail={copy.callsShortcutHangUpDetail(locale)} />
          </RowGroup>
        </>
      )}
      <RowGroup>
        <SwitchRow preferences={preferences} name="call.messageBox" title={copy.callsMessageBox(locale)} detail={copy.callsMessageBoxDetail(locale)} />
        <LinkRow title={copy.callsHistory(locale)} detail={copy.callsHistoryDetail(locale)} value={log.length === 0 ? copy.callsNoneYet(locale) : copy.callsCount(locale, { count: log.length })} open={() => open('calls/history')} />
      </RowGroup>
    </>
  );
}
