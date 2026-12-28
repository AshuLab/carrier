import { AccountMark } from '@/components/AccountMark';
import { FileMark } from '@/components/FileMark';
import { RefreshCwIcon } from '@/components/icons';
import { useState } from 'react';
import { CopyLine } from '@/components/CopyLine';
import { Row, RowGroup } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { ToolRow } from '../../core/machine/checks.ts';
import { toolDetail, toolState } from './words.ts';

const locale = navigator.language;
const isProgram = ({ tool }: ToolRow) => tool === 'git' || tool === 'gh';

/** A tool, how it stands and the command that puts it right. */
export const ToolLine = ({ row }: { row: ToolRow }) => (
  <Row icon={row.tool === 'git' ? <FileMark path=".gitignore" className="size-6" /> : row.tool === 'gh' ? <span className="text-[0.8125rem] font-bold text-foreground">gh</span> : <AccountMark account={{ name: row.tool, harness: row.tool }} className="size-4.5!" />} title={copy.onboardingToolName(locale, { which: row.tool })} detail={toolDetail(row, locale)} below={row.command && <CopyLine text={row.command} />}>
    {row.state === 'checking' ? <Spinner /> : <Badge variant={row.state === 'ready' ? 'success' : row.tool === 'gh' ? 'secondary' : 'warning'}>{toolState(row, locale)}</Badge>}
  </Row>
);

/** What this machine has for a session to start, with the command that puts right what is missing. */
export function ToolsStep({ rows, look }: { rows: ToolRow[]; look(): Promise<unknown> }) {
  const [isLooking, setLooking] = useState(false);
  const again = () => {
    setLooking(true);
    void look().finally(() => setLooking(false));
  };
  const row = (one: ToolRow) => <ToolLine key={one.tool} row={one} />;
  return (
    <>
      <RowGroup title={copy.onboardingAgentsGroup(locale)}>{rows.filter((one) => isProgram(one) === false).map(row)}</RowGroup>
      <RowGroup title={copy.engineGroupPrograms(locale)} action={<Button type="button" variant="ghost" size="sm" disabled={isLooking} onClick={again}>{isLooking ? <Spinner /> : <RefreshCwIcon />}{copy.pieceCheckAgain(locale)}</Button>}>{rows.filter(isProgram).map(row)}</RowGroup>
    </>
  );
}
