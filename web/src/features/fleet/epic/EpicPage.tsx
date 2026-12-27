import { PanelRightIcon } from '@/components/icons';
import { useMemo, useState } from 'react';
import { useIsMobile } from '@/hooks/use-mobile';
import { WithPanel } from '@/components/WithPanel';
import { WebLink } from '@/components/WebLink';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { MessageScroller, MessageScrollerButton, MessageScrollerContent, MessageScrollerProvider, MessageScrollerViewport } from '@/components/ui/message-scroller';
import { Tabs, TabsContent, TabsList, TabsTrigger } from '@/components/ui/tabs';
import type { Navigation } from '../../../core/app/navigation.ts';
import * as copy from '../../../core/copy/copy.generated.ts';
import type { EpicActions } from '../../../core/fleet/epics/actions.ts';
import { pipeline } from '../../../core/fleet/epics/pipeline.ts';
import { epicReadings } from '../../../core/fleet/epics/readings.ts';
import { pullRequestUrl, type EpicRow, type Snapshot } from '../../../core/fleet/epics/rows.ts';
import { epicSessions } from '../../../core/fleet/epics/sessions.ts';
import { changedFiles } from '../../../core/fleet/epics/files.ts';
import type { Fleet } from '../../../core/fleet/fleet.ts';
import type { Preferences } from '../../../core/preferences/preferences.ts';
import type { FleetConfig } from '../../../core/settings/roles.ts';
import { widthOf } from '../../chat/Feed.tsx';
import { PageHeader } from '../../shell/PageHeader.tsx';
import { useResource } from '../../useResource.ts';
import { issueUrl, shortName } from '../home-words.ts';
import { AgentOutput } from './AgentOutput.tsx';
import { EpicTitle } from './EpicTitle.tsx';
import { FilesChanged } from './FilesChanged.tsx';
import { Inspector } from './Inspector.tsx';
import { PipelineStrip } from './PipelineStrip.tsx';
import { pullRequestOf } from './detail-rows.ts';

const locale = navigator.language;
type Props = { fleet: Fleet; where: Navigation; chosen: Preferences; config?: FleetConfig; row: EpicRow; actions: EpicActions; snapshot: Snapshot };

/** One epic: where it is, what its agents did and the files they changed, with its slices, review and figures beside it. */
export function EpicPage({ fleet, where, chosen, config, row, actions, snapshot }: Props) {
  const { repo, issue } = row;
  const readings = useMemo(() => epicReadings(fleet, { repo, issue }), [fleet, repo, issue]);
  const { value: detail } = useResource(readings.detail);
  const { value: ran, refused: noSessions } = useResource(readings.sessions);
  const { value: files, refused: noFiles } = useResource(readings.files);
  const [tab, setTab] = useState<'output' | 'files'>('output');
  const isNarrow = useIsMobile();
  const [hasInspector = isNarrow === false, setInspector] = useState<boolean>();
  const sessions = ran && epicSessions(ran, config);
  const pr = pullRequestOf(row, detail);
  const changed = files ? changedFiles(files).count : 0;
  return (
    <>
      <PageHeader where={where} title={shortName(row)}>
        {pr !== undefined && <WebLink to={pullRequestUrl(repo, pr)}>{copy.epicsOpenPr(locale)}</WebLink>}
        <WebLink to={issueUrl(row)}>{copy.epicsOpenIssue(locale)}</WebLink>
        <Button variant="ghost" size="icon-sm" aria-pressed={hasInspector} aria-label={copy.epicsToolbarInspectorHelp(locale)} title={copy.epicsToolbarInspectorHelp(locale)} onClick={() => setInspector(hasInspector === false)}><PanelRightIcon /></Button>
      </PageHeader>
      <WithPanel label={copy.epicsToolbarInspectorHelp(locale)} size={340} panel={hasInspector && <Inspector {...{ row, detail, sessions, chosen }} now={snapshot.now} />}>
        <div className="shrink-0 overflow-x-auto border-b px-5 py-2.5"><div className={widthOf(chosen)}><PipelineStrip steps={pipeline(row, detail)} isWorking={row.state === 'running'} /></div></div>
        <MessageScrollerProvider autoScroll={tab === 'output' && chosen['chat.followOutput']} defaultScrollPosition="end">
          <MessageScroller className="flex-1">
            <MessageScrollerViewport>
              <MessageScrollerContent className="gap-5 p-5">
                <EpicTitle row={row} />
                <Tabs value={tab} onValueChange={setTab} className="gap-5">
                  <TabsList variant="line">
                    <TabsTrigger value="output">{copy.epicsTabAgentOutput(locale)}</TabsTrigger>
                    <TabsTrigger value="files">{copy.epicsTabFilesChanged(locale)}{changed > 0 && <Badge variant="secondary">{changed}</Badge>}</TabsTrigger>
                  </TabsList>
                  <TabsContent value="output"><AgentOutput {...{ fleet, actions, row, snapshot, detail, chosen, sessions }} refused={noSessions?.message} /></TabsContent>
                  <TabsContent value="files"><FilesChanged {...{ fleet, files }} epic={row} refused={noFiles?.message} /></TabsContent>
                </Tabs>
              </MessageScrollerContent>
            </MessageScrollerViewport>
            {tab === 'output' && <MessageScrollerButton />}
          </MessageScroller>
        </MessageScrollerProvider>
      </WithPanel>
    </>
  );
}
