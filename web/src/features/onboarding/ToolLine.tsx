import { CopyLine } from '@/components/CopyLine';
import { FileMark } from '@/components/FileMark';
import { Row } from '@/components/Rows';
import { Badge } from '@/components/ui/badge';
import { Spinner } from '@/components/ui/spinner';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import type { ToolRow } from '../../core/machine/checks.ts';
import { toolDetail, toolState } from './words.ts';

const locale = navigator.language;

/** A program, how it stands and the command that puts it right. */
export const ToolLine = ({ row }: { row: ToolRow }) => (
  <Row icon={row.tool === 'git' ? <FileMark path=".gitignore" className="size-6" /> : <span className="text-[0.8125rem] font-bold text-foreground">gh</span>} title={copy.onboardingToolName(locale, { which: row.tool })} detail={toolDetail(row, locale)} below={row.command && <CopyLine text={row.command} />}>
    {row.state === 'checking' ? <Spinner /> : <Badge variant={row.state === 'ready' ? 'success' : row.tool === 'gh' ? 'secondary' : 'warning'}>{toolState(row, locale)}</Badge>}
  </Row>
);
