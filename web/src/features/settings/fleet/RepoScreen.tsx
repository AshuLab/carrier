import { useState, useSyncExternalStore } from 'react';
import { useAsk } from '@/components/Ask';
import { LinkRow } from '@/components/LinkRow';
import { Row, RowGroup } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { LOCAL } from '../../../core/app/hosts.ts';
import * as copy from '../../../core/copy/copy.generated.ts';
import { expand } from '../../../core/projects/workspace.ts';
import { timeAgoWords } from '../../../core/preferences/time.ts';
import { roleRows, type FleetConfig, type RoleName, type RoleRow } from '../../../core/settings/roles.ts';
import { identityOfProfile } from '../../../core/settings/identities.ts';
import { projectName } from '../projects/project-words.ts';
import { useScreenTitle } from '../screen-title.ts';
import { usePreferences } from '../preference-rows.tsx';
import type { SettingsProps } from '../settings-props.ts';
import { EpicRail } from './EpicRail.tsx';
import { useProblem } from './FleetSettings.tsx';
import { OwnReviewers } from './OwnReviewers.tsx';
import { epicCounts } from './watching-words.ts';
import { SignerAvatar } from './SignerAvatar.tsx';
import { useOffers } from './role-rows.tsx';

const locale = navigator.language;

/** A repository Fleet watches: how it goes, who works in it and where it is. */
export function RepoScreen(props: SettingsProps & { config: FleetConfig; repo: string }) {
  const { config, repo, settings, hosts, fleet, epics, preferences, open } = props;
  const { catalog } = hosts.find(LOCAL)!;
  const { projects, info } = useSyncExternalStore(catalog.subscribe, catalog.state);
  const { value: snapshot } = useSyncExternalStore(fleet.snapshot.subscribe, fleet.snapshot.state);
  const { status } = useSyncExternalStore(fleet.subscribe, fleet.state);
  const chosen = usePreferences(preferences);
  const [isLooking, setLooking] = useState(false);
  const ask = useAsk();
  const problem = useProblem(settings);
  const offers = useOffers(props);
  const rows = roleRows(config, offers?.accounts.map(({ name }) => name) ?? [], repo).filter(({ extra }) => !extra);
  const row = (one: RoleRow) => (
    <LinkRow
      key={one.key} avatar={<SignerAvatar identity={identityOfProfile(config, one.value.profile)} account={offers?.accounts.find(({ name }) => name === one.value.provider)} />} title={copy.rolesRole(locale, { which: one.key as RoleName })} detail={copy.rolesPurpose(locale, { which: one.key as RoleName })}
      value={<><span className="flex min-w-0 flex-col items-end"><span className="truncate text-foreground">{[one.value.model ?? copy.rolesNoModel(locale), one.value.effort].filter(Boolean).join(' · ')}</span><span className="truncate">{one.value.profile ?? copy.rolesNoIdentity(locale)}</span></span>{one.problems.length > 0 ? <Badge variant="warning">{copy.rolesNeedsAttention(locale)}</Badge> : <Badge variant={Object.keys(one.own).length > 0 ? 'info' : 'secondary'}>{Object.keys(one.own).length > 0 ? copy.rolesOwn(locale) : copy.rolesSameAsEverywhere(locale)}</Badge>}</>}
      open={() => open(`watching/${encodeURIComponent(repo)}/${one.key}`)}
    />
  );
  const isRunning = status === 'connected' && snapshot !== undefined;
  const now = isRunning ? snapshot.watched.find((one) => one.repo === repo) : undefined;
  const counts = isRunning ? epicCounts(snapshot, repo).map(({ words }) => words).join(' · ') : '';
  const checked = !isRunning ? copy.watchingCarrierStopped(locale) : now === undefined ? copy.watchingNotInUse(locale) : now.lastCheckedAt === null ? copy.watchingNotCheckedYet(locale) : copy.watchingCheckedAgo(locale, { ago: timeAgoWords(now.lastCheckedAt, Date.now(), chosen, locale) });
  const project = projects.find((one) => one.repo === repo);
  useScreenTitle(repo, project ? projectName(project) : copy.watchingNoProject(locale));
  const stop = async () => {
    const when = isRunning ? 'now' : 'other';
    const detail = !isRunning ? copy.watchingRemovalUnknown(locale, { when }) : counts === '' ? copy.watchingRemovalNone(locale, { when }) : copy.watchingRemovalSome(locale, { when, epics: counts });
    const said = await ask({ title: copy.watchingStopAlert(locale, { repo }), detail, action: copy.watchingStopTitle(locale), destructive: true });
    if (said !== undefined && (await settings.change('stop', 'unwatchProject', { repo })) !== undefined) open('watching');
  };
  const check = () => {
    setLooking(true);
    void epics.checkNow().finally(() => setLooking(false));
  };
  return (
    <>
      <RowGroup title={copy.watchingGroupStatus(locale)}>
        <Row title={copy.watchingEpics(locale)} detail={counts || copy.watchingNone(locale)} />
        <Row title={copy.watchingLastCheck(locale)} detail={checked} problem={now?.error ?? undefined}>{isRunning && <Button size="sm" variant="secondary" disabled={isLooking} title={copy.watchingCheckNowHelp(locale)} onClick={check}>{copy.watchingCheckNow(locale)}</Button>}</Row>
      </RowGroup>
      <RowGroup title={copy.watchingGroupWho(locale)} note={copy.watchingWhoFooter(locale)}>
        <EpicRail config={config} rows={rows} row={row} offLead={<Row isOff avatar={<SignerAvatar />} title={copy.rolesRole(locale, { which: 'leadReviewer' })} detail={copy.rolesPurpose(locale, { which: 'leadReviewer' })}><Badge variant="secondary">{copy.rolesOff(locale)}</Badge></Row>} />
      </RowGroup>
      <OwnReviewers {...props} />
      <RowGroup title={copy.watchingGroupRepository(locale)}>
        {project ? <LinkRow title={copy.watchingProject(locale)} detail={projectName(project)} value={copy.watchingOpenProject(locale)} open={() => open(`projects/${encodeURIComponent(project.path)}`)} /> : <Row title={copy.watchingProject(locale)} detail={copy.watchingNotAProject(locale)} />}
        {project && <Row title={copy.watchingClone(locale)} note={project.path}>{project.status === 'ok' && <Button size="sm" variant="secondary" onClick={() => void props.ask('showFile', { path: expand(project.path, info?.home ?? '') }).catch(() => {})}>{copy.watchingReveal(locale)}</Button>}</Row>}
        <Row title={copy.watchingOnGitHub(locale)} note={`github.com/${repo}`}><Button size="sm" variant="secondary" nativeButton={false} render={<a href={`https://github.com/${repo}`} target="_blank" rel="noreferrer noopener" />}>{copy.watchingOpenOnGitHub(locale)}</Button></Row>
      </RowGroup>
      <RowGroup>
        <Row title={copy.watchingStopTitle(locale)} detail={copy.watchingStopDetail(locale)} problem={problem('stop')}><Button size="sm" variant="destructive" onClick={() => void stop()}>{copy.watchingStopButton(locale)}</Button></Row>
      </RowGroup>
    </>
  );
}
