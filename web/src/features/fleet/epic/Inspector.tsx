import { Tabs, TabsContent, TabsList, TabsTrigger } from '@/components/ui/tabs';
import * as copy from '../../../core/copy/copy.generated.ts';
import type { EpicDetail } from '../../../core/fleet/epics/pipeline.ts';
import type { EpicRow } from '../../../core/fleet/epics/rows.ts';
import type { EpicSession } from '../../../core/fleet/epics/sessions.ts';
import type { Preferences } from '../../../core/preferences/preferences.ts';
import { DetailsTab } from './DetailsTab.tsx';
import { detailGroups } from './detail-rows.ts';
import { ReviewTab } from './ReviewTab.tsx';
import { SlicesTab } from './SlicesTab.tsx';

const locale = navigator.language;
type Props = { row: EpicRow; detail?: EpicDetail; sessions?: EpicSession[]; now: number; chosen: Preferences };

/** Beside an epic: its slices, its review and its figures. */
export function Inspector(props: Props) {
  const tabs = [
    { id: 'slices', title: copy.epicsTabSlices(locale), content: <SlicesTab {...props} /> }, { id: 'review', title: copy.epicsTabReview(locale), content: <ReviewTab {...props} /> },
    { id: 'details', title: copy.epicsTabDetails(locale), content: <DetailsTab groups={detailGroups(props)} /> },
  ];
  return (
    <Tabs defaultValue="slices" className="min-h-0 flex-1 gap-0">
      <div className="shrink-0 border-b p-2"><TabsList className="w-full">{tabs.map(({ id, title }) => <TabsTrigger key={id} value={id}>{title}</TabsTrigger>)}</TabsList></div>
      {tabs.map(({ id, content }) => <TabsContent key={id} value={id} className="min-h-0 overflow-y-auto p-3">{content}</TabsContent>)}
    </Tabs>
  );
}
