import { BotIcon, FolderIcon, InboxIcon, PencilIcon, TerminalIcon } from 'lucide-react';
import { useState } from 'react';
import { Bars, Figure } from '@/components/Bars';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { CopyLine } from '@/components/CopyLine';
import { Dot, type Tone } from '@/components/Dot';
import { EmptyLine, EmptyState } from '@/components/EmptyState';
import { FoldCard, FoldRow } from '@/components/FoldCard';
import { LinkRow } from '@/components/LinkRow';
import { Meter } from '@/components/Meter';
import { Notice, Problem } from '@/components/Notice';
import { QrCode } from '@/components/QrCode';
import { Row, RowGroup } from '@/components/Rows';
import { Segmented } from '@/components/Segmented';
import { SaveField } from '@/components/SaveField';
import { SidebarSection } from '@/components/SidebarSection';
import { Slots } from '@/components/Slots';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Switch } from '@/components/ui/switch';
import { Piece } from './Piece.tsx';

const tones: Tone[] = ['attention', 'good', 'bad', 'news', 'quiet', 'asleep'];

/** Carrier's own pieces: `web/COMPONENTS.md` says which to use for what. */
export function Carrier() {
  const [pace, setPace] = useState('normal');
  const [section, setSection] = useState('one');
  const [query, setQuery] = useState<string>();
  return (
    <>
      <Piece name="EmptyState, EmptyLine">
        <EmptyState className="border" icon={<InboxIcon />} title="No sessions yet" line="Sessions you start are listed here."><Button size="sm">New session</Button></EmptyState>
        <EmptyState className="border" isLoading title="Reading the folder" line="Asking the host for its files." />
        <EmptyLine>No sessions match</EmptyLine>
      </Piece>
      <Piece name="FoldCard, FoldRow">
        <FoldCard status="done" title="Changed" accessory={<><PencilIcon /><TerminalIcon /></>} summary="3 steps" alert="1 failed" time="11s" startsOpen>
          <FoldRow icon={<PencilIcon />} title="Edit src/cart.ts" time="1s">What it changed.</FoldRow>
          <FoldRow status="failed" title="pnpm test" time="9s">What it said.</FoldRow>
        </FoldCard>
        <FoldCard status="running" title="Reading the tests" summary="1 step" time="4s" />
        <FoldCard status="done" icon={<BotIcon />} title="Opens a screen" go={() => {}} />
        <FoldCard status="failed" title="Preparing the worktree" action={<Button size="xs" variant="ghost">Cancel</Button>} footer="Under the line, also while it is folded." />
      </Piece>
      <Piece name="Notice, Problem">
        <Notice title="Notifications are off" action={<Button size="sm" variant="outline">Allow</Button>}>The browser asks once.</Notice>
        <Problem title="The turn failed" action={<Button size="sm" variant="outline">Continue</Button>}>The agent could not be reached.</Problem>
      </Piece>
      <Piece name="RowGroup, Row, LinkRow">
        <div className="w-full">
          <RowGroup title="Pace" note="A note about the group.">
            <Row title="Check now" detail="What it does."><Switch aria-label="Check now" /></Row>
            <Row title="Pace" problem="It must be a number"><ChoiceSelect label="Pace" value={pace} choices={[{ value: 'normal', words: 'Normal' }, { value: 'fast', words: 'Fast' }]} choose={(next) => setPace(next)} /></Row>
            <Row title="Name"><SaveField label="Name" value="Shop" save={() => {}} /></Row>
            <Row title="Address" below={<CopyLine text="127.0.0.1:7420" />} />
            <LinkRow icon={<FolderIcon />} title="Shop" detail="~/work/shop" value="me/shop" open={() => {}} />
          </RowGroup>
        </div>
      </Piece>
      <Piece name="Segmented"><Segmented label="Pace" value={pace} choices={[{ value: 'normal', words: 'Normal' }, { value: 'fast', words: 'Fast' }]} choose={(next) => setPace(next)} /></Piece>
      <Piece name="Dot, Badge">
        {tones.map((tone) => <span key={tone} className="flex items-center gap-2 text-sm"><Dot tone={tone} />{tone}</span>)}
        <Badge variant="success">Running</Badge><Badge variant="warning">Needs you</Badge><Badge variant="destructive">Failed</Badge><Badge variant="secondary">Idle</Badge>
      </Piece>
      <Piece name="Figure, Bars, Meter, Slots">
        <Figure name="Tokens" value="1.2M" note="Input, cache and output" />
        <Bars label="Words by day" className="h-16 w-60" bars={[3, 5, 0, 8].map((value, at) => ({ key: String(at), words: `Day ${at}: ${value}`, value }))} />
        <span className="flex w-40 items-center gap-2 text-sm"><Meter solid={0.4} refilling={0.2} />60%</span>
        <span className="flex w-40 items-center gap-2 text-sm"><Slots busy={2} total={3} />2/3</span>
      </Piece>
      <Piece name="SidebarSection">
        <div className="flex h-48 w-72 flex-col border bg-sidebar">
          <SidebarSection icon={<InboxIcon />} title="Sessions" badge={<Badge variant="secondary">4</Badge>} isOpen={section === 'one'} press={() => setSection('one')} search={{ query, setQuery, label: 'Search', closeLabel: 'Close' }}><EmptyLine>What it lists</EmptyLine></SidebarSection>
          <SidebarSection icon={<BotIcon />} title="Fleet" isOpen={section === 'two'} press={() => setSection('two')} below={<Slots busy={1} total={3} />}><EmptyLine>Its epics</EmptyLine></SidebarSection>
        </div>
      </Piece>
      <Piece name="QrCode"><QrCode text="carrier://example" label="An example" /></Piece>
    </>
  );
}
