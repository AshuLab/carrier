import { version } from '../../../../package.json';
import { useSyncExternalStore } from 'react';
import { Row, RowGroup } from '@/components/Rows';
import { Segmented } from '@/components/Segmented';
import { Button } from '@/components/ui/button';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { timeAgoWords } from '../../core/preferences/time.ts';
import { REPOSITORY } from '../../core/app/repository.ts';
import { updateDelays, updateWords, type Updates, type UpdatesState } from '../../core/updates/updates.ts';
import { useUpdates } from '../useUpdates.ts';
import { CarrierMark } from '../shell/CarrierMark.tsx';
import { SwitchRow, usePreferences } from './preference-rows.tsx';
import type { SettingsProps } from './settings-props.ts';

const locale = navigator.language;
const links = [[copy.aboutLinkReleaseNotes(locale), `${REPOSITORY}/releases`], [copy.aboutLinkDocumentation(locale), `${REPOSITORY}/tree/main/docs`], [copy.aboutLinkGitHub(locale), REPOSITORY]] as const;

const NONE: UpdatesState = { phase: { is: 'none' }, isUnchecked: false };
const none = () => NONE;
const never = () => () => {};

export function AboutPage({ desktop, firstRun, preferences }: SettingsProps) {
  const updates = useUpdates(desktop?.updates);
  return (
    <>
      <RowGroup title={copy.aboutGroupAbout(locale)}>
        <div className="flex items-center gap-4 p-4">
          <span aria-hidden className="grid size-16 shrink-0 place-items-center rounded-2xl bg-foreground text-background"><CarrierMark className="w-10" /></span>
          <div className="flex flex-col gap-2">
            <div><h3 className="text-lg leading-tight font-semibold">{copy.appName(locale)}</h3><p className="text-xs text-muted-foreground select-text">{copy.aboutVersion(locale, { version })}</p></div>
            <div className="flex flex-wrap gap-2">{links.map(([words, href]) => <LinkButton key={href} href={href}>{words}</LinkButton>)}</div>
          </div>
        </div>
        <Row title={copy.aboutStarTitle(locale)} detail={copy.aboutStarDetail(locale)}><LinkButton href={REPOSITORY}>{copy.aboutStarButton(locale)}</LinkButton></Row>
        <Row title={copy.onboardingWelcomeTitle(locale)} detail={copy.aboutWelcomeDetail(locale)}><Button size="sm" variant="secondary" onClick={firstRun.show}>{copy.sessionOpen(locale)}</Button></Row>
      </RowGroup>
      {desktop && updates !== undefined && <UpdatesGroup updates={updates ?? undefined} preferences={preferences} />}
      {desktop && <RowGroup title={copy.aboutGroupEngine(locale)}><Row title={copy.aboutRowEngine(locale)} detail={copy.lifecycleEngineInApp(locale)} /></RowGroup>}
    </>
  );
}

const LinkButton = ({ href, children }: { href: string; children: string }) => <Button size="sm" variant="secondary" nativeButton={false} render={<a href={href} target="_blank" rel="noreferrer noopener" />}>{children}</Button>;

/** A build that is replaced by nothing (one of a clone) has them too, off and saying so. */
function UpdatesGroup({ updates, preferences }: { updates?: Updates; preferences: SettingsProps['preferences'] }) {
  const { phase, checkedAt, isUnchecked, isChecking, held } = useSyncExternalStore(updates?.subscribe ?? never, updates?.state ?? none);
  const chosen = usePreferences(preferences);
  const isOff = updates === undefined;
  const words = updateWords(phase, locale);
  const checked = checkedAt === undefined ? undefined : copy.aboutLastChecked(locale, { when: timeAgoWords(checkedAt, Date.now(), chosen, locale) });
  const found = held ? copy.updatesHeld(locale, { version: held }) : isUnchecked ? copy.pieceCheckFailed(locale) : copy.pieceUpToDate(locale);
  const says = isOff ? copy.aboutNoUpdates(locale) : isChecking ? copy.pieceChecking(locale) : words?.says ?? [found, checked].filter(Boolean).join(' · ');
  return (
    <RowGroup title={copy.aboutGroupUpdates(locale)}>
      <Row title={copy.aboutRowCarrier(locale, { version })} detail={<span role="status">{says}</span>}>
        {(words?.isWorking || isChecking) && <Spinner role="presentation" />}
        {words ? <Button size="sm" disabled={words.isWorking} onClick={updates?.press}>{words.button}</Button> : <Button size="sm" variant="secondary" disabled={isOff || isChecking} onClick={updates?.checkNow}>{copy.aboutCheckNow(locale)}</Button>}
      </Row>
      <SwitchRow preferences={preferences} name="updates.check" disabled={isOff} title={copy.aboutRowCheck(locale)} detail={copy.aboutRowCheckDetail(locale)} />
      {phase.isByHand !== true && <SwitchRow preferences={preferences} name="updates.install" disabled={isOff || chosen['updates.check'] === false} title={copy.aboutRowInstall(locale)} detail={copy.aboutRowInstallDetail(locale)} />}
      <Row title={copy.aboutRowDelay(locale)} detail={copy.aboutRowDelayDetail(locale)} below={<Segmented label={copy.aboutRowDelay(locale)} disabled={isOff} value={String(chosen['updates.delayDays'])} choices={updateDelays.map((days) => ({ value: String(days), words: copy.updatesDelay(locale, { days }) }))} choose={(days) => preferences.set('updates.delayDays', Number(days))} />} />
    </RowGroup>
  );
}
