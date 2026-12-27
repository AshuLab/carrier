import { useEffect, useState } from 'react';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { Row, RowGroup } from '@/components/Rows';
import { SaveField } from '@/components/SaveField';
import { Button } from '@/components/ui/button';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../core/copy/copy.generated.ts';
import { SwitchRow, usePreferences } from '../settings/preference-rows.tsx';
import type { SettingsProps } from '../settings/settings-props.ts';
import { serverNames } from './words.ts';

const locale = navigator.language;
const sample = copy.dictationCleanupSample(locale);

/** What rewrites a dictation: a model of LM Studio or Ollama on this machine, with the person's words for it. */
export function CleanupScreen({ preferences, dictation }: SettingsProps) {
  const chosen = usePreferences(preferences);
  const { 'dictation.cleanup.enabled': isOn, 'dictation.cleanup.server': server, 'dictation.cleanup.model': model, 'dictation.cleanup.prompt': prompt } = chosen;
  const [found, setFound] = useState<{ models: string[]; problem?: string }>();
  const [tried, setTried] = useState<{ text?: string; problem?: string; seconds?: number }>();
  const [isTrying, setTrying] = useState(false);
  useEffect(() => {
    let isMine = true;
    setFound(undefined);
    if (server !== undefined) dictation.cleanupModels().then((models) => void (isMine && setFound({ models })), (error: Error) => void (isMine && setFound({ models: [], problem: error.message })));
    return () => void (isMine = false);
  }, [dictation, server]);
  const tryIt = async () => {
    const from = Date.now();
    setTrying(true);
    try {
      setTried({ text: await dictation.tryCleanup(sample), seconds: (Date.now() - from) / 1000 });
    } catch (error) {
      setTried({ problem: (error as Error).message });
    } finally {
      setTrying(false);
    }
  };
  const isSet = server !== undefined && model !== undefined;
  return (
    <>
      <RowGroup title={copy.cleanupGroupTitle(locale)} note={copy.cleanupGroupFooterOn(locale)}>
        <SwitchRow preferences={preferences} name="dictation.cleanup.enabled" title={copy.cleanupGroupToggle(locale)} detail={isOn && isSet === false ? copy.cleanupGroupToggleDetailNeeds(locale) : copy.cleanupGroupToggleDetail(locale)} />
        <Row title={copy.cleanupGroupServer(locale)} detail={copy.cleanupGroupServerDetail(locale)} problem={found?.problem}>
          <ChoiceSelect label={copy.cleanupGroupServer(locale)} empty={copy.dictationCleanupNoServer(locale)} value={server} choices={[{ value: 'lmStudio', words: serverNames.lmStudio }, { value: 'ollama', words: serverNames.ollama }]} choose={dictation.chooseServer} />
        </Row>
        <Row title={copy.cleanupGroupModel(locale)} detail={server === undefined ? copy.cleanupGroupModelDetailNoServer(locale) : found?.problem ? copy.cleanupGroupModelDetailDown(locale) : copy.cleanupGroupModelDetail(locale)}>
          {server !== undefined && found === undefined && <Spinner />}
          <ChoiceSelect label={copy.cleanupGroupModel(locale)} empty={copy.rolesChoose(locale)} disabled={server === undefined || (found?.models.length ?? 0) === 0} value={model} choices={(found?.models ?? []).map((name) => ({ value: name, words: name }))} choose={(name) => preferences.set('dictation.cleanup.model', name)} />
        </Row>
        <Row title={copy.cleanupGroupPrompt(locale)} detail={copy.cleanupGroupPromptDetail(locale)} below={<SaveField label={copy.cleanupGroupPromptLabel(locale)} lines={5} value={prompt} save={(text) => preferences.set('dictation.cleanup.prompt', text)} />} />
      </RowGroup>
      <RowGroup title={copy.cleanupGroupTry(locale)}>
        <Row title={copy.cleanupGroupDictated(locale)} detail={sample}><Button size="sm" variant="outline" disabled={isOn === false || isSet === false || isTrying} onClick={() => void tryIt()}>{isTrying && <Spinner />}{isTrying ? copy.cleanupGroupCleaning(locale) : copy.cleanupGroupCleanSample(locale)}</Button></Row>
        <Row title={copy.cleanupGroupCleaned(locale)} detail={<span role="status" className="whitespace-pre-wrap">{tried?.text ?? copy.cleanupGroupPlaceholder(locale)}</span>} problem={tried?.problem}>{tried?.seconds !== undefined && <span className="text-xs text-muted-foreground">{copy.cleanupGroupSeconds(locale, { seconds: tried.seconds.toFixed(1) })}</span>}</Row>
      </RowGroup>
    </>
  );
}
