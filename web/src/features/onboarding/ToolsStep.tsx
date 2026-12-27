import { BotIcon, GitBranchIcon, GitPullRequestIcon, RefreshCwIcon } from '@/components/icons';
import { useState, type ReactNode } from 'react';
import { CopyLine } from '@/components/CopyLine';
import { Row, RowGroup } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../core/copy/copy.generated.ts';
import type { ToolRow } from '../../core/machine/checks.ts';
import { toolDetail, toolState } from './words.ts';

const locale = navigator.language;
const isProgram = ({ tool }: ToolRow) => tool === 'git' || tool === 'gh';

/** What this machine has for a session to start, with the command that puts right what is missing. Also in Settings › Server. */
export function ToolsStep({ rows, look, children }: { rows: ToolRow[]; look(): Promise<unknown>; /** Before the programs. */ children?: ReactNode }) {
  const [isLooking, setLooking] = useState(false);
  const again = () => {
    setLooking(true);
    void look().finally(() => setLooking(false));
  };
  const row = (one: ToolRow) => (
    <Row key={one.tool} icon={one.tool === 'git' ? <GitBranchIcon /> : one.tool === 'gh' ? <GitPullRequestIcon /> : <BotIcon />} title={copy.onboardingToolName(locale, { which: one.tool })} detail={toolDetail(one, locale)} below={one.command && <CopyLine text={one.command} />}>
      {one.state === 'checking' ? <Spinner /> : <Badge variant={one.state === 'ready' ? 'secondary' : 'outline'}>{toolState(one, locale)}</Badge>}
    </Row>
  );
  return (
    <>
      <RowGroup title={copy.onboardingAgentsGroup(locale)}>{rows.filter((one) => isProgram(one) === false).map(row)}</RowGroup>
      <RowGroup title={copy.engineGroupPrograms(locale)} action={<Button type="button" variant="ghost" size="sm" disabled={isLooking} onClick={again}>{isLooking ? <Spinner /> : <RefreshCwIcon />}{copy.pieceCheckAgain(locale)}</Button>}>{children}{rows.filter(isProgram).map(row)}</RowGroup>
    </>
  );
}
