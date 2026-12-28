import { AccountMark } from '@/components/AccountMark';
import { LineCounts } from '@/components/LineCounts';
import { ProjectTile } from '@/components/ProjectTile';
import { BotIcon, ChevronLeftIcon, ChevronRightIcon, FolderIcon, InboxIcon, PencilIcon, SleepIcon, SparklesIcon, TerminalIcon } from '@/components/icons';
import { useState } from 'react';
import { Bars, Figure } from '@/components/Bars';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { CopyLine } from '@/components/CopyLine';
import { Dot, type Tone } from '@/components/Dot';
import { Facts } from '@/components/Facts';
import { EmptyLine, EmptyState } from '@/components/EmptyState';
import { Capsule } from '@/components/Capsule';
import { chipLook } from '@/components/chip-look';
import { CodePanel } from '@/components/CodePanel';
import { FoldCard, FoldRow } from '@/components/FoldCard';
import { KindChip } from '@/components/KindChip';
import { StepNode, StepNodes } from '@/components/StepNode';
import { InfoTip } from '@/components/InfoTip';
import { LinkRow } from '@/components/LinkRow';
import { Meter, MeterWords } from '@/components/Meter';
import { Notice, Problem } from '@/components/Notice';
import { QrCode } from '@/components/QrCode';
import { Row, RowGroup, SectionLabel } from '@/components/Rows';
import { Segmented } from '@/components/Segmented';
import { SaveField } from '@/components/SaveField';
import { HeaderSearch } from '@/components/HeaderSearch';
import { ShareBar, ShareDot } from '@/components/ShareBar';
import { SidebarSection } from '@/components/SidebarSection';
import { Slots } from '@/components/Slots';
import { PeekCard } from '@/components/PeekCard';
import { PickLine } from '@/components/PickLine';
import { RowButton } from '@/components/RowButton';
import { StepPage } from '@/components/StepPage';
import { WebLink } from '@/components/WebLink';
import { WithPanel } from '@/components/WithPanel';
import { Item, ItemContent } from '@/components/ui/item';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { MarkPicker } from '@/components/MarkPicker';
import { NumberField } from '@/components/NumberField';
import { SearchField } from '@/components/SearchField';
import { StateWords } from '@/components/StateWords';
import { StatusCard } from '@/components/StatusCard';
import { TailscaleMark } from '@/components/TailscaleMark';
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
        <FoldCard status="done" title="Changed" accessory={<StepNodes><StepNode tone="thought" label="1 thought"><SparklesIcon /></StepNode><StepNode label="1 file changed"><PencilIcon /></StepNode><StepNode label="1 command"><TerminalIcon /></StepNode></StepNodes>} summary="3 steps" alert="1 failed" time="11s" startsOpen>
          <FoldRow icon={<PencilIcon />} title="Edit src/cart.ts" time="1s">What it changed.</FoldRow>
          <FoldRow status="failed" title="pnpm test" time="9s">What it said.</FoldRow>
        </FoldCard>
        <FoldCard status="running" glow="working" title={<span className="flex items-center gap-2"><KindChip color="shell" icon={<TerminalIcon />}>Shell</KindChip>Running pnpm test…</span>} summary="· step 3" time="4s" />
        <FoldCard status="running" glow="waiting" title={<KindChip color="attention">Needs you</KindChip>} summary="· step 3" time="9s" />
        <FoldCard status="done" icon={<BotIcon />} title="Opens a screen" go={() => {}} />
        <FoldCard status="failed" title="Preparing the worktree" action={<Button size="xs" variant="ghost">Cancel</Button>} footer="Under the line, also while it is folded." />
      </Piece>
      <Piece name="Capsule">
        <Capsule><Button variant="ghost" size="icon-sm" aria-label="Back"><ChevronLeftIcon /></Button><Button variant="ghost" size="icon-sm" aria-label="Forward"><ChevronRightIcon /></Button></Capsule>
        <Capsule isWorking><Button variant="ghost" size="sm"><BotIcon />1</Button><Button variant="ghost" size="sm"><TerminalIcon />2</Button></Capsule>
      </Piece>
      <Piece name="Notice, Problem">
        <Notice icon={<SleepIcon />} title="This session is asleep">A message wakes it up.</Notice>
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
            <LinkRow title="Sign in with a passkey" detail="shop #12 · review limit reached" action={<WebLink to="https://github.com">Open issue</WebLink>} open={() => {}} />
            <Row title={<>Lanes<InfoTip>What it is, in one or two sentences.</InfoTip></>}><WebLink asTag to="https://github.com">me/shop</WebLink></Row>
          </RowGroup>
        </div>
      </Piece>
      <Piece name="StatusCard">
        <div className="flex w-full flex-col gap-2">{(['good', 'attention', 'quiet'] as const).map((tone) => <StatusCard key={tone} tone={tone} title="Ready to dictate" action={<Switch aria-label="Dictation" />}>What it rests on.</StatusCard>)}</div>
      </Piece>
      <Piece name="NumberField, SearchField, MarkPicker, StateWords, TailscaleMark">
        <NumberField label="Days" value={15} least={1} unit="days" save={() => {}} />
        <div className="w-60"><SearchField label="Filter" query={query ?? ''} setQuery={setQuery} /></div>
        <MarkPicker label="Icon" value="bot" shown={<BotIcon className="size-4" />} choices={[{ value: 'bot', words: 'Bot', mark: <BotIcon /> }, { value: 'folder', words: 'Folder', mark: <FolderIcon /> }]} choose={() => {}} />
        <StateWords tone="good">Ready</StateWords>
        <TailscaleMark />
      </Piece>
      <Piece name="Segmented"><Segmented label="Pace" value={pace} choices={[{ value: 'normal', words: 'Normal' }, { value: 'fast', words: 'Fast' }]} choose={(next) => setPace(next)} /><div className="w-80"><Segmented isWide tone="warning" label="Pace" value={pace} choices={[{ value: 'normal', words: 'Normal' }, { value: 'fast', words: 'Fast' }]} choose={(next) => setPace(next)} /></div><Segmented isQuiet label="Pace" value={pace} choices={[{ value: 'normal', words: 'Normal' }, { value: 'fast', words: 'Fast' }]} choose={(next) => setPace(next)} /></Piece>
      <Piece name="CodePanel, chipLook"><div className="w-96"><CodePanel title="Shell" copies="pnpm test"><pre className="p-3 font-mono text-xs">pnpm test</pre></CodePanel></div><p className="text-sm">Run <code className={chipLook}>pnpm test</code> first.</p></Piece>
      <Piece name="Dot, Badge">
        {tones.map((tone) => <span key={tone} className="flex items-center gap-2 text-sm"><Dot tone={tone} />{tone}</span>)}
        <Badge variant="info">Running</Badge><Badge variant="success">Ready</Badge><Badge variant="warning">Needs you</Badge><Badge variant="destructive">Failed</Badge><Badge variant="secondary">Idle</Badge>
      </Piece>
      <Piece name="ProjectTile, AccountMark, LineCounts">
        <ProjectTile path="/w/shop" name="shop" /><ProjectTile path="/w/api" name="my-api" icon={{ color: 'teal', mark: 'cube' }} /><ProjectTile path="" name="" scratch /><ProjectTile path="/w/shop" name="shop" isQuiet /><ProjectTile path="/w/shop" name="shop" isQuiet turning="working" /><ProjectTile path="/w/shop" name="shop" isQuiet turning="background" />
        {['claude', 'codex', 'agy'].map((harness) => <AccountMark key={harness} account={{ name: harness, harness }} />)}<AccountMark account={{ name: 'work', harness: 'claude', icon: 'briefcase', color: 'orange' }} />
        <LineCounts added={86} removed={12} /><LineCounts added={98096} removed={1393} isQuiet />
      </Piece>
      <Piece name="Facts, PeekCard">
        <Facts facts={[{ label: 'Branch', value: 'fix/cart' }, { label: 'Turns', value: 7 }]} />
        <PeekCard trigger={<Button variant="outline" />} card={<p>What it is, in more words.</p>}>Stop here</PeekCard>
      </Piece>
      <Piece name="SectionLabel, Figure, Bars, Meter, Slots">
        <SectionLabel>Records</SectionLabel>
        <Figure isMain name="Tokens" value="1.2M" note="Input, cache and output" /><Figure name="Words" value="320" />
        <Bars label="Words by day" className="mb-6 h-16 w-60" scale={String} bars={[3, 5, 0, 8].map((value, at) => ({ key: String(at), words: `Day ${at}: ${value}`, value, detail: <Facts facts={[{ label: 'Day', value: at }, { label: 'Words', value }]} /> }))} />
        <span className="flex w-40 items-center gap-2 text-sm"><Meter solid={0.4} refilling={0.2} /><MeterWords used={0.6} /></span>
        <span className="flex w-40 items-center gap-2 text-sm"><Meter solid={0.94} /><MeterWords used={0.94} /></span>
        <span className="flex w-40 items-center gap-2 text-sm"><Slots busy={2} total={3} />2/3</span>
        <span className="flex w-40 items-center gap-2 text-sm"><Slots busy={1} total={4} next="stopped" />Review</span>
      </Piece>
      <Piece name="ShareBar, ShareDot"><div className="w-60"><ShareBar shares={[{ key: 'main', value: 6, color: 'var(--primary)' }, { key: 'other', value: 3, color: 'var(--color-pink-500)' }]} /></div><span className="flex items-center gap-1.5 text-sm"><ShareDot color="var(--color-pink-500)" />3 MB</span></Piece>
      <Piece name="HeaderSearch"><HeaderSearch label="Search" closeLabel="Close" query={query ?? ''} setQuery={setQuery} /></Piece>
      <Piece name="SidebarSection">
        <div className="flex h-48 w-72 flex-col border bg-sidebar">
          <SidebarSection icon={<InboxIcon />} title="Sessions" count={4} isOpen={section === 'one'} press={() => setSection('one')} search={{ query, setQuery, label: 'Search', closeLabel: 'Close' }}><EmptyLine>What it lists</EmptyLine></SidebarSection>
          <SidebarSection icon={<BotIcon />} title="Fleet" isOpen={section === 'two'} press={() => setSection('two')} below={<Slots busy={1} total={3} />}><EmptyLine>Its epics</EmptyLine></SidebarSection>
        </div>
      </Piece>
      <Piece name="PickLine"><div className="flex w-80 flex-col"><PickLine icon={<BotIcon />} words="me/shop" detail="~/code/shop" pick={() => {}} /><PickLine stacked words="Fix the total of the cart" detail="shop" pick={() => {}} /><PickLine words="Not found" off /><PickLine chosen words="Opus" detail="The chosen one" /><PickLine chosen={false} words="Haiku" /></div></Piece>
      <Piece name="RowButton"><Item variant="outline" className="relative w-80 hover:bg-muted/50"><ItemContent><RowButton>The whole row</RowButton></ItemContent><Button variant="ghost" size="sm" className="relative">Another</Button></Item></Piece>
      <Piece name="StepPage"><div className="h-96 w-full border"><StepPage step="one" at={0} total={3} icon={<BotIcon className="size-10" />} title="Set up Fleet" lead="What it asks, in a line or two." next={() => {}} back={() => {}} /></div></Piece>
      <Piece name="WithPanel"><div className="flex h-40 w-full border"><WithPanel label="Panel resize handle" size={320} panel={<EmptyLine>The panel</EmptyLine>}><EmptyLine>The page</EmptyLine></WithPanel></div></Piece>
      <Piece name="QrCode"><QrCode text="carrier://example" label="An example" /></Piece>
    </>
  );
}
