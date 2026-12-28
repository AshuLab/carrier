import { useState } from 'react';
import { CopyLine } from '@/components/CopyLine';
import { FileMark } from '@/components/FileMark';
import { RefreshCwIcon, TerminalIcon } from '@/components/icons';
import { Row, RowGroup } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../../core/copy/copy.generated.ts';
import { toolRows, type Checks } from '../../../core/machine/checks.ts';
import { ToolLine } from '../../onboarding/ToolsStep.tsx';
import { CarrierMark } from '../../shell/CarrierMark.tsx';
import { useResource } from '../../useResource.ts';

const locale = navigator.language;
const Ready = () => <Badge variant="success">{copy.onboardingToolState(locale, { which: 'ready' })}</Badge>;

/** What the server runs with: Carrier itself, `git`, `gh` and where they are looked for. */
export function ProgramsScreen({ checks }: { checks: Checks }) {
  const found = useResource(checks);
  const [isLooking, setLooking] = useState(false);
  const programs = found.programs === 'noAnswer' ? undefined : found.programs;
  const again = () => {
    setLooking(true);
    void checks.look().finally(() => setLooking(false));
  };
  return (
    <>
      <RowGroup title={copy.engineGroupPrograms(locale)} below={<Button type="button" variant="secondary" size="sm" className="rounded-full" disabled={isLooking} onClick={again}>{isLooking ? <Spinner /> : <RefreshCwIcon />}{copy.pieceCheckAgain(locale)}</Button>}>
        {programs && <Row icon={<CarrierMark className="w-4.5 text-primary" />} title="carrier" detail={copy.engineVersion(locale, { version: programs.carrier.version })} note={programs.carrier.path}><Ready /></Row>}
        {programs?.node && <Row icon={<FileMark path="package.json" className="size-6" />} title="node" detail={copy.engineVersion(locale, { version: programs.node.version.replace('v', '') })} note={programs.node.path}><Ready /></Row>}
        {toolRows(found).filter(({ tool }) => tool === 'git' || tool === 'gh').map((row) => <ToolLine key={row.tool} row={row} />)}
      </RowGroup>
      {programs && <RowGroup title={copy.engineGroupEnvironment(locale)}><Row icon={<TerminalIcon />} title="PATH" detail={copy.enginePathDetail(locale)} note={programs.path}><CopyLine isInline label="PATH" text={programs.path} hidesText /></Row></RowGroup>}
    </>
  );
}
