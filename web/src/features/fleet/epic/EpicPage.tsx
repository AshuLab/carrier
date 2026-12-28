import { ArrowLeftIcon, PanelRightIcon } from '@/components/icons';
import { useState } from 'react';
import { useIsMobile } from '@/hooks/use-mobile';
import { WithPanel } from '@/components/WithPanel';
import { Button } from '@/components/ui/button';
import type { Navigation } from '../../../core/app/navigation.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { HostConnection } from '../../../../../src/client/host/host.ts';
import { widthOf } from '../../chat/Feed.tsx';
import { PageHeader } from '../../shell/PageHeader.tsx';
import { epicTitle, shortName } from '../epic-words.ts';
import { agentSession } from './agent-session.ts';
import { AgentSessionPage } from './AgentSessionPage.tsx';
import { EpicPanel } from './EpicPanel.tsx';
import { EpicTimeline } from './EpicTimeline.tsx';
import { EpicTitle } from './EpicTitle.tsx';
import { epicPanel } from './panel-words.ts';
import { useEpic, type EpicParts } from './useEpic.ts';

const locale = navigator.language;
type Props = EpicParts & { where: Navigation; host: HostConnection; /** The execution of the agent whose session is open. */ agent?: string };

/** One epic: its steps, or the session of one of its agents, with how it is on GitHub beside it. */
export function EpicPage({ where, host, agent, ...parts }: Props) {
  const { fleet, row, chosen, actions, answers } = parts;
  const shown = useEpic(parts);
  const { detail, input, times, isOff } = shown;
  const isNarrow = useIsMobile();
  const [hasPanel = isNarrow === false, setPanel] = useState<boolean>();
  const session = agent === undefined ? undefined : agentSession(agent, input);
  const here = { repo: row.repo, issue: row.issue };
  const back = () => where.openEpic(here);
  const label = copy.epicsToolbarInspectorHelp(locale);
  return (
    <WithPanel label={label} size={300} panel={hasPanel && <EpicPanel panel={epicPanel(row, detail, times, isOff)} />} header={
      <PageHeader where={where} title={agent === undefined ? shortName(row) : (session?.title ?? epicTitle(row))} subtitle={agent === undefined ? undefined : copy.epicsSessionAgentOf(locale, { title: epicTitle(row) })}>
        {agent !== undefined && <Button variant="ghost" size="sm" onClick={back}><ArrowLeftIcon />{copy.epicsSessionBack(locale)}</Button>}
        <Button id="panel-switch" variant="ghost" size="icon-sm" aria-pressed={hasPanel} aria-label={label} title={label} onClick={() => setPanel(hasPanel === false)}><PanelRightIcon /></Button>
      </PageHeader>
    }>
      <div hidden={agent !== undefined} className="min-h-0 flex-1 overflow-y-auto p-5 pt-2.5">
        <div className={`${widthOf(chosen)} flex flex-col gap-5`}>
          <EpicTitle {...{ row, detail, times, isOff }} />
          <EpicTimeline {...{ row, shown, actions, answers, host, chosen }} isCovered={agent !== undefined} open={(id) => where.openEpic(here, id)} />
        </div>
      </div>
      {shown.given && <p role="status" className="sr-only">{shown.given.note ?? copy.epicsAnswerSent(locale)}</p>}
      {agent !== undefined && <AgentSessionPage key={agent} {...{ fleet, session, shown, actions, answers, host, chosen, back }} />}
    </WithPanel>
  );
}
