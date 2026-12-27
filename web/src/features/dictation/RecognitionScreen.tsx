import { Badge } from '@/components/ui/badge';
import { Row, RowGroup } from '@/components/Rows';
import * as copy from '../../core/copy/copy.generated.ts';
import { ModelList } from '../settings/ModelList.tsx';
import { languageName, megabytes } from '../settings/model-words.ts';
import { SelectRow, SwitchRow, usePreferences } from '../settings/preference-rows.tsx';
import type { SettingsProps } from '../settings/settings-props.ts';
import { useResource } from '../useResource.ts';

const locale = navigator.language;
const AUTOMATIC = '';

export function RecognitionScreen({ preferences, models }: SettingsProps) {
  const { 'dictation.enabled': isOn, 'dictation.language': language } = usePreferences(preferences);
  const { models: all = [] } = useResource(models);
  const id = models.chosen(locale.slice(0, 2)).dictation;
  const model = all.find((one) => one.id === id);
  const detects = model?.does === 'hears' && model.detectsLanguage;
  const languages = model?.languages ?? [];
  const hint = languages.length === 1 ? copy.dictationLanguageHintEnglishOnly(locale) : detects ? (language ? copy.dictationLanguageHintDetects(locale) : copy.dictationLanguageHintAutomatic(locale)) : model && copy.dictationLanguageHintOneLanguage(locale, { model: model.name });
  const used = all.reduce((bytes, one) => bytes + (one.state.is === 'ready' ? one.bytes : 0), 0);
  return (
    <>
      <ModelList
        audio={models} title={copy.dictationGroupModels(locale)} note={copy.dictationModelsFooter(locale)} use="dictation" language={locale.slice(0, 2)} shows={(one) => one.does === 'hears'}
        detail={(one) => one.does === 'hears' && <Badge variant="outline">{one.partial === 'chunked' ? copy.dictationTextLive(locale) : copy.dictationTextAtTheEnd(locale)}</Badge>}
        deleteWords={() => copy.dictationDeleteModelMessage(locale)}
      />
      {all.length > 0 && (
        <RowGroup title={copy.dictationLanguage(locale)}>
          <SelectRow preferences={preferences} name="dictation.language" disabled={isOn === false || model === undefined} title={copy.dictationLanguage(locale)} detail={hint} choices={[...(detects || model === undefined ? [{ value: AUTOMATIC, words: copy.dictationLanguageAutomatic(locale) }] : []), ...languages.map((code) => ({ value: code, words: languageName(code) }))]} />
        </RowGroup>
      )}
      <RowGroup title={copy.dictationGroupMemory(locale)}>
        <SwitchRow preferences={preferences} name="dictation.model.keepReady" disabled={isOn === false} title={copy.dictationKeepReady(locale)} detail={copy.dictationKeepReadyDetail(locale)} />
        <SelectRow preferences={preferences} name="dictation.model.releaseAfter" disabled={isOn === false} title={copy.dictationReleaseTitle(locale)} detail={copy.dictationReleaseDetail(locale)} choices={[5, 15, 30, 60, 0].map((minutes) => ({ value: minutes, words: copy.dictationReleaseAfter(locale, { minutes }) }))} />
      </RowGroup>
      <RowGroup title={copy.dictationGroupStorage(locale)}>
        <Row title={copy.dictationDownloadedModels(locale)} detail={copy.dictationDownloadedModelsDetail(locale, { size: megabytes(used) })} />
      </RowGroup>
    </>
  );
}
