import { useMemo } from 'react';
import type { FileExplorer } from '../../core/files/explorer.ts';
import type { FileLinks } from '../../core/files/links.ts';
import { messageWidths } from '../../core/chat/look.ts';
import { sampleSummary, sampleWork } from '../../core/chat/samples.ts';
import * as copy from '../../core/copy/copy.generated.ts';
import { AgentMessage } from '../chat/AgentMessage.tsx';
import { gaps } from '../chat/Feed.tsx';
import { PersonMessage } from '../chat/PersonMessage.tsx';
import { ToolRun } from '../chat/ToolRun.tsx';
import { usePreferences } from './preference-rows.tsx';
import { Preview } from './Preview.tsx';
import type { SettingsProps } from './settings-props.ts';

const locale = navigator.language;
const none = { found: {} };
const links = { subscribe: () => () => {}, state: () => none, ask: () => {} } as unknown as FileLinks; // the sample names no file
const nothing = () => {};

/** A short conversation as the person set it, with the feed's own rows. Its column is to the frame as the chosen width is to the widest. */
export function ConversationPreview({ preferences }: Pick<SettingsProps, 'preferences'>) {
  const chosen = usePreferences(preferences);
  const [work, at] = useMemo(() => {
    const written = Date.now() - 120_000;
    return [sampleWork(written), written] as const;
  }, []);
  const share = messageWidths[chosen['appearance.messageWidth']] / messageWidths.widest;
  return (
    <Preview>
      <div className="w-full rounded-lg border border-dashed p-2">
        <div className={`mx-auto flex flex-col py-3 ${gaps[chosen['chat.messageSpacing']]}`} style={{ width: `${share * 100}%` }}>
          <PersonMessage>{copy.fixtureSampleUserMessage(locale)}</PersonMessage>
          <ToolRun run={work} chosen={chosen} openSubagent={nothing} openSession={nothing} titleOf={() => undefined} />
          <AgentMessage row={{ id: 'sample-agent', row: 'agent', text: copy.fixtureSampleAgentMessage(locale), writing: false }} turn={{ summary: sampleSummary, at }} isLast chosen={chosen} links={links} files={{} as FileExplorer} openHere={nothing} />
        </div>
      </div>
    </Preview>
  );
}
