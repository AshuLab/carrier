import { RowGroup } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import { callVoiceModel } from '../../../../src/client/audio/models.ts';
import { callLanguages } from '../../../../src/client/call/language.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { useResource } from '../useResource.ts';
import { CallNeedsNotice } from './CallNeedsNotice.tsx';
import { CallVoices } from './CallVoices.tsx';
import { ModelLanguages, ModelList } from './ModelList.tsx';
import { languageName } from './model-words.ts';
import { SelectRow, usePreferences } from './preference-rows.tsx';
import { useScreenTitle } from './screen-title.ts';
import type { SettingsProps } from './settings-props.ts';

const locale = navigator.language;
type Best = Parameters<typeof copy.callsBestFor>[1]['what'];
const Best = ({ what }: { what: Best }) => <Badge variant={what === 'alternative' ? 'secondary' : 'info'}>{copy.callsBestFor(locale, { what })}</Badge>;

/** The language of a call, how it sounds, and the models that speak and hear. */
export function CallVoiceScreen(props: SettingsProps) {
  const { preferences, models, calls } = props;
  const chosen = usePreferences(preferences);
  const { models: all = [] } = useResource(models);
  const language = calls.language();
  const speaking = callVoiceModel(all, chosen['call.voiceModel'], language);
  useScreenTitle(copy.callsVoiceAndModels(locale));
  return (
    <>
      <RowGroup note={copy.callsLanguageFooter(locale)}>
        <SelectRow preferences={preferences} name="call.language" title={copy.callsLanguage(locale)} detail={copy.callsLanguageDetail(locale)} choices={[{ value: '', words: `${copy.callsAutomatic(locale)} (${languageName(language)})` }, ...callLanguages.map((code) => ({ value: code as string, words: languageName(code) }))]} />
      </RowGroup>
      <CallNeedsNotice {...props} />
      {speaking && <CallVoices key={`${speaking.id} ${language}`} {...props} model={speaking} language={language} />}
      <ModelList audio={models} title={copy.callsVoiceModel(locale)} note={copy.callsVoiceModelFooter(locale)} use="callVoice" language={language} shows={(model) => model.does === 'speaks' && model.languages.includes(language)} columns={[copy.callsColumnVoices(locale), copy.callsColumnBest(locale)]} has={(model) => model.does === 'speaks' && copy.callsVoiceCount(locale, { count: model.voices.length })} badge={() => <Best what="speed" />} deleteWords={(size) => copy.callsDeleteModelMessage(locale, { size })} />
      <ModelList audio={models} title={copy.callsListeningModel(locale)} note={copy.callsListeningModelFooter(locale)} use="callEar" language={language} shows={(model) => model.does === 'hears' && model.inCalls && model.languages.includes(language)} columns={[copy.dictationColumnLanguages(locale), copy.callsColumnBest(locale)]} has={(model) => <ModelLanguages model={model} />} badge={({ id }) => <Best what={id === 'parakeet-ultra' ? 'noise' : 'alternative'} />} deleteWords={(size) => copy.callsDeleteSharedMessage(locale, { size })} />
    </>
  );
}
