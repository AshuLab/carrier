import { version } from '../../../../package.json';
import { useEffect, useState, useSyncExternalStore } from 'react';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../core/copy/copy.generated.ts';
import { timeAgoWords } from '../../core/preferences/time.ts';
import { updateDelays, updateWords, type Updates } from '../../core/updates/updates.ts';
import { CarrierMark } from '../shell/CarrierMark.tsx';
import { SelectRow, SwitchRow, usePreferences } from './preference-rows.tsx';
import type { SettingsProps } from './settings-props.ts';

const locale = navigator.language;
const REPOSITORY = 'https://github.com/AshuLab/carrier';
const links = [[copy.aboutLinkReleaseNotes(locale), `${REPOSITORY}/releases`], [copy.aboutLinkDocumentation(locale), `${REPOSITORY}/tree/main/docs`], [copy.aboutLinkGitHub(locale), REPOSITORY]] as const;

export function AboutPage({ desktop, firstRun, preferences }: SettingsProps) {
  const [updates, setUpdates] = useState<Updates>();
  useEffect(() => void desktop?.updates.then((found) => setUpdates(found)), [desktop]);
  return (
    <>
      <div className="flex flex-col items-center gap-2 py-4"><CarrierMark className="h-8" /><p className="text-sm text-muted-foreground">{copy.aboutVersion(locale, { version })}</p></div>
      <RowGroup title={copy.aboutGroupAbout(locale)}>
        <Row title={copy.onboardingWelcomeTitle(locale)} detail={copy.aboutWelcomeDetail(locale)}><Button size="sm" variant="outline" onClick={firstRun.show}>{copy.aboutWelcomeAgain(locale)}</Button></Row>
        <Row title={copy.aboutStarTitle(locale)} detail={copy.aboutStarDetail(locale)}><Button size="sm" variant="outline" nativeButton={false} render={<a href={REPOSITORY} target="_blank" rel="noreferrer noopener" />}>{copy.aboutStarButton(locale)}</Button></Row>
        <div className="flex flex-wrap gap-4 px-4 py-3 text-sm">{links.map(([words, href]) => <a key={href} className="underline underline-offset-3" href={href} target="_blank" rel="noreferrer noopener">{words}</a>)}</div>
      </RowGroup>
      {updates && <UpdatesGroup updates={updates} preferences={preferences} />}
    </>
  );
}

function UpdatesGroup({ updates, preferences }: { updates: Updates; preferences: SettingsProps['preferences'] }) {
  const { phase, checkedAt, isUnchecked } = useSyncExternalStore(updates.subscribe, updates.state);
  const chosen = usePreferences(preferences);
  const words = updateWords(phase, locale);
  const checked = checkedAt === undefined ? undefined : copy.aboutLastChecked(locale, { when: timeAgoWords(checkedAt, Date.now(), chosen, locale) });
  return (
    <RowGroup title={copy.aboutGroupUpdates(locale)}>
      <Row title={words?.says ?? (isUnchecked ? copy.pieceCheckFailed(locale) : copy.pieceUpToDate(locale))} detail={checked}>
        {words?.isWorking && <Spinner />}
        {words ? <Button size="sm" disabled={words.isWorking} onClick={updates.press}>{words.button}</Button> : <Button size="sm" variant="outline" onClick={updates.checkNow}>{copy.aboutCheckNow(locale)}</Button>}
      </Row>
      <SwitchRow preferences={preferences} name="updates.check" title={copy.aboutRowCheck(locale)} detail={copy.aboutRowCheckDetail(locale)} />
      <SwitchRow preferences={preferences} name="updates.install" title={copy.aboutRowInstall(locale)} detail={copy.aboutRowInstallDetail(locale)} />
      <SelectRow preferences={preferences} name="updates.delayDays" title={copy.aboutRowDelay(locale)} detail={copy.aboutRowDelayDetail(locale)} choices={updateDelays.map((days) => ({ value: days, words: copy.updatesDelay(locale, { days }) }))} />
    </RowGroup>
  );
}
