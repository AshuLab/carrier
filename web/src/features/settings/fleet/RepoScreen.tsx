import { BotIcon } from '@/components/icons';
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
import { roleRows, type FleetConfig, type RoleName } from '../../../core/settings/roles.ts';
import { usePreferences } from '../preference-rows.tsx';
import type { SettingsProps } from '../settings-props.ts';
import { useProblem } from './FleetSettings.tsx';
import { OwnReviewers } from './OwnReviewers.tsx';
import { roleHeadline } from './role-words.ts';
import { epicCounts } from './watching-words.ts';
import { useAccounts } from './role-rows.tsx';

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
  const accounts = useAccounts(props).map(({ value }) => value);
  const isRunning = status === 'connected' && snapshot !== undefined;
  const now = isRunning ? snapshot.watched.find((one) => one.repo === repo) : undefined;
  const counts = isRunning ? epicCounts(snapshot, repo) : '';
  const checked = !isRunning ? copy.watchingCarrierStopped(locale) : now === undefined ? copy.watchingNotInUse(locale) : now.lastCheckedAt === null ? copy.watchingNotCheckedYet(locale) : copy.watchingCheckedAgo(locale, { ago: timeAgoWords(now.lastCheckedAt, Date.now(), chosen, locale) });
  const project = projects.find((one) => one.repo === repo);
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
      <h2 className="px-1 text-base font-medium">{repo}</h2>
      <RowGroup title={copy.watchingGroupStatus(locale)}>
        <Row title={copy.watchingEpics(locale)} detail={counts || copy.watchingNone(locale)} />
        <Row title={copy.watchingLastCheck(locale)} detail={checked} problem={now?.error ?? undefined}>{isRunning && <Button size="sm" variant="outline" disabled={isLooking} title={copy.watchingCheckNowHelp(locale)} onClick={check}>{copy.watchingCheckNow(locale)}</Button>}</Row>
      </RowGroup>
      <RowGroup title={copy.watchingGroupWho(locale)} note={copy.watchingWhoFooter(locale)}>
        {roleRows(config, accounts, repo).filter(({ extra }) => !extra).map((row) => <LinkRow key={row.key} icon={<BotIcon />} title={copy.rolesRole(locale, { which: row.key as RoleName })} detail={roleHeadline(row.value)} value={row.problems.length > 0 ? <Badge variant="destructive">{copy.rolesNeedsAttention(locale)}</Badge> : Object.keys(row.own).length > 0 ? copy.rolesOwn(locale) : copy.rolesSameAsEverywhere(locale)} open={() => open(`watching/${encodeURIComponent(repo)}/${row.key}`)} />)}
      </RowGroup>
      <OwnReviewers {...props} />
      <RowGroup title={copy.watchingGroupRepository(locale)}>
        {project ? <LinkRow title={copy.watchingProject(locale)} detail={project.path} value={copy.watchingOpenProject(locale)} open={() => open(`projects/${encodeURIComponent(project.path)}`)} /> : <Row title={copy.watchingProject(locale)} detail={copy.watchingNotAProject(locale)} />}
        {project && <Row title={copy.watchingClone(locale)} detail={<span className="font-mono">{project.path}</span>}>{project.status === 'ok' && <Button size="sm" variant="outline" onClick={() => void props.ask('showFile', { path: expand(project.path, info?.home ?? '') }).catch(() => {})}>{copy.watchingReveal(locale)}</Button>}</Row>}
        <Row title={copy.watchingOnGitHub(locale)} detail={`github.com/${repo}`}><Button size="sm" variant="outline" nativeButton={false} render={<a href={`https://github.com/${repo}`} target="_blank" rel="noreferrer noopener" />}>{copy.watchingOpenOnGitHub(locale)}</Button></Row>
        <Row title={copy.watchingStopTitle(locale)} detail={copy.watchingStopDetail(locale)} problem={problem('stop')}><Button size="sm" variant="destructive" onClick={() => void stop()}>{copy.watchingStopButton(locale)}</Button></Row>
      </RowGroup>
    </>
  );
}
