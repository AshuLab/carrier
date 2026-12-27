import { Row, RowGroup } from '@/components/Rows';
import { WebLink } from '@/components/WebLink';
import { Badge } from '@/components/ui/badge';
import type { DetailGroup, DetailRow } from './detail-rows.ts';

function Value({ value, tone, url }: DetailRow) {
  if (value === undefined) return <span className="text-muted-foreground">—</span>;
  if (tone) return <Badge variant={tone} className="h-auto whitespace-normal">{value}</Badge>;
  return url ? <WebLink asTag to={url}><span className="max-w-36 truncate">{value}</span></WebLink> : <span className="text-right text-sm wrap-anywhere">{value}</span>;
}

/** The figures of an epic in groups. */
export const DetailsTab = ({ groups }: { groups: DetailGroup[] }) => (
  <div className="flex flex-col gap-4">
    {groups.map(({ title, rows }) => <RowGroup key={title} title={title}>{rows.map((row) => <Row key={row.label} title={row.label} detail={row.note}><Value {...row} /></Row>)}</RowGroup>)}
  </div>
);
