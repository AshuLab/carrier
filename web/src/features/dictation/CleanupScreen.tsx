import { cn } from 'cn';
import { useEffect, useState, type ReactNode } from 'react';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { Notice } from '@/components/Notice';
import { Row, RowGroup } from '@/components/Rows';
import { SaveField } from '@/components/SaveField';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Skeleton } from '@/components/ui/skeleton';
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
      <RowGroup title={copy.cleanupGroupTitle(locale)} note={isOn && copy.cleanupGroupFooterOn(locale)}>
        <SwitchRow preferences={preferences} name="dictation.cleanup.enabled" title={copy.cleanupGroupToggle(locale)} detail={isOn && isSet === false ? copy.cleanupGroupToggleDetailNeeds(locale) : copy.cleanupGroupToggleDetail(locale)} />
        {isOn && (
          <>
            <Row title={copy.cleanupGroupServer(locale)} detail={copy.cleanupGroupServerDetail(locale)} problem={found?.problem}>
              {found && <Badge variant={found.problem ? 'warning' : 'success'}>{found.problem ? copy.cleanupGroupNotRunning(locale) : copy.cleanupGroupRunning(locale)}</Badge>}
              <ChoiceSelect label={copy.cleanupGroupServer(locale)} empty={copy.dictationCleanupNoServer(locale)} value={server} choices={[{ value: 'lmStudio', words: serverNames.lmStudio }, { value: 'ollama', words: serverNames.ollama }]} choose={dictation.chooseServer} />
            </Row>
            <Row title={copy.cleanupGroupModel(locale)} detail={server === undefined ? copy.cleanupGroupModelDetailNoServer(locale) : found?.problem ? copy.cleanupGroupModelDetailDown(locale) : copy.cleanupGroupModelDetail(locale)}>
              {server !== undefined && found === undefined && <Spinner />}
              <ChoiceSelect label={copy.cleanupGroupModel(locale)} empty={copy.rolesChoose(locale)} disabled={server === undefined} value={model} choices={[...new Set([...(model ? [model] : []), ...(found?.models ?? [])])].map((name) => ({ value: name, words: name }))} choose={(name) => preferences.set('dictation.cleanup.model', name)} />
            </Row>
            <Row title={copy.cleanupGroupPrompt(locale)} detail={copy.cleanupGroupPromptDetail(locale)} below={<SaveField label={copy.cleanupGroupPromptLabel(locale)} lines={5} value={prompt} save={(text) => preferences.set('dictation.cleanup.prompt', text)} />} />
            <Row title={copy.cleanupGroupTry(locale)} detail={copy.cleanupGroupTryDetail(locale)} below={
              <div className="flex flex-col gap-3">
                <Sample name={copy.cleanupGroupDictated(locale)}><span className="text-muted-foreground">{sample}</span></Sample>
                <Button size="sm" variant="secondary" className="self-center rounded-full" disabled={isSet === false || isTrying} onClick={() => void tryIt()}>{copy.cleanupGroupCleanSample(locale)}</Button>
                {tried?.problem ? <Notice title={copy.cleanupGroupCouldNot(locale)}>{tried.problem}</Notice> : (
                  <Sample name={copy.cleanupGroupCleaned(locale)} isEmpty={isTrying === false && tried === undefined} end={isTrying ? <><Spinner role="presentation" className="size-3" />{copy.cleanupGroupCleaning(locale)}</> : tried?.seconds !== undefined && copy.cleanupGroupSeconds(locale, { seconds: tried.seconds.toFixed(1) })}>
                    {isTrying ? <span aria-hidden className="flex flex-col gap-2 py-1"><Skeleton className="h-2" /><Skeleton className="mr-20 h-2" /></span> : tried?.text ?? <span className="text-xs text-muted-foreground">{copy.cleanupGroupPlaceholder(locale)}</span>}
                  </Sample>
                )}
              </div>
            } />
          </>
        )}
      </RowGroup>
    </>
  );
}

/** A text of the test under its name: the one it is given, or what came out. */
const Sample = ({ name, end, isEmpty, children }: { name: string; end?: ReactNode; isEmpty?: boolean; children: ReactNode }) => (
  <div role="status" className={cn('flex flex-col gap-1.5 rounded-md p-3', isEmpty ? 'border border-dashed' : 'bg-foreground/5')}>
    <div className="flex items-center gap-1.5 text-xs text-muted-foreground tabular-nums"><span className="flex-1 text-[0.625rem] font-semibold tracking-wide uppercase">{name}</span>{end}</div>
    <div className="text-sm whitespace-pre-wrap">{children}</div>
  </div>
);
