# Components

The shared pieces of the page: which one to use, and what its code does not say.
They are the web's side of [`CarrierUI`](../apple/Sources/CarrierUI/COMPONENTS.md), with the same names and the same rules where both have one, so a thing looks and works the same in every app.
Each is drawn, in all its variants, in the first tab of the gallery: `pnpm --filter ./web dev` and open `/components.html`.

A screen puts these together and adds only its layout.
What shows up in two screens becomes a piece here, with a row in this table and a place in `src/gallery/Carrier.tsx`.
`src/components/ui/` is what they are made of (shadcn over Base UI).
There is one copy of each, and our style is inside it, so a change of look is made once:

1. `src/index.css` has the tokens: the colors of each theme, the sizes and the radius.
2. `src/components/ui/` has the shape of each control: a `Button` is round, a `Select` and an `InputGroup` are filled and have no line. A look every use has goes there, as the default or as a `variant` or `size`.
3. The pieces of this table put them together, and a screen says only where things go.

A `className` in a screen that changes the shape, the fill or the height of a control is a variant that is missing in `ui/`.
A piece only puts those together: what shadcn has (a button, a radio, a table, a card, a row) is never drawn again, neither here nor in a screen.

| Piece | Use it for | Not for |
|---|---|---|
| `PageHeader` (`features/shell`) | The top of every page, in one line: what it belongs to (`of`), its title, a quiet word after it and what can be done | A title inside a page (`RowGroup`) |
| `Capsule` | Buttons of a header that go together, with a line between them; `isWorking` sends a light round it | One button with words (`Button`) |
| `SidebarSection` | A section of the sidebar: its row with its `count` or its state at the `end`, a search and tools that show when it is pointed at, and the list that opens under it | A group inside a list |
| `HeaderActions` (`features/settings`) | What can be done on a page of Settings as a whole, in its header | What is done to one row (`Row`) |
| `HeaderSearch` | The search of a page, in its header: a button that opens its field | The search of a section of the sidebar (`SidebarSection`) |
| `EmptyState` | Nothing to show, or its content on its way (`isLoading`): what it is, why, and what can be done | One line inside a list, a picker or the sidebar (`EmptyLine`) |
| `FoldCard` | A thing that happened, in one line of fixed slots that folds its detail: a run of steps, a delegation, a preparation, an execution | A row of Settings (`Row`), a row that opens a page of Settings (`LinkRow`) |
| `FoldRow` | A step inside a `FoldCard`, that can open too | |
| `StepNode`, `StepNodes` | What a step was, as an icon in a circle: `thought` in violet, `failed` in red; several, one beside the next | An account (`AccountMark`), a project (`ProjectTile`) |
| `KindChip` | What the agent waits on now, in the color of its kind (`semantic.toolCall` of the tokens) | A state or a tag (`Badge`) |
| `Facts` | What is known of something, each with its name before it, in a card or a popover | A setting (`Row`), a figure (`Figure`) |
| `PeekCard` | More of a row of the sidebar, for who stops on it | What a click opens (`Popover`), a word on a button (its `title`) |
| `Notice`, `Problem` | What the person should know, or what went wrong, over what it is about; `icon` says what a notice is about | The problem of one row (its `problem`), a word that goes away (`toast`), a question (`useAsk`) |
| `RowGroup`, `Row`, `LinkRow` | A titled card of rows, a row with its control, a row that opens a screen; `icon` or `avatar` before the words, `tone` on its corner, `below` for what does not fit at the end | |
| `StatusCard` | Whether what a page is about works, at its top: the answer, what it rests on and what to do | Something that went wrong with one thing (`Problem`, `problem` of a `Row`) |
| `StateWords` | A state at the end of a row: its color and its word | A state that needs to stand out (`Badge`) |
| `Preview` (`features/settings`) | How the choices of a group look, inside its card | |
| `PageTile` (`features/settings`) | The mark of a page of Settings, in the color it has in every app | The icon of a row (`Tile`) |
| `PickLine` | One thing to pick in a list: its icon, its words, what says more of it and its badges at the `end`; with `chosen`, a tick on the one that is | A menu (`DropdownMenu`), a list with a filter (`Combobox`) |
| `RowButton` | The words of a row that press the whole of it, when the row has other buttons too | A row of Settings (`LinkRow`) |
| `StepPage` | A screen of a guide: where it is in it, what it asks, and back and next (the first run, the setup of Fleet) | A form of Settings |
| `WithPanel` | A panel at the right of the page that the person can resize (the files, the pull request of an epic); in a narrow window it goes under the content | The sidebar |
| `WebLink` | Something that opens in the browser: a button or, among words, a tag (`asTag`) | A link inside what an agent wrote (`Markdown`) |
| `InfoTip` | More about the words beside it, for who wants it | What everyone has to read (`detail` of a `Row`) |
| `ChoiceSelect` | One of a list | A few short ones that fit side by side (`Segmented`) |
| `SearchSelect` | One of a long list, found by typing; with `takesTyped`, also a name that is not in it | A short list (`ChoiceSelect`) |
| `Segmented` | One of a few short ones, all in sight: a range, a metric; `isWide` fills its place, `isQuiet` has no edge, for the tabs of a list or of a band, and `tone` colors the chosen one when it says how safe it is | More than five, or long words (`ChoiceSelect`) |
| `ModelChoice` (`features/settings`) | Who does it, in one button: the account, its model and its reasoning | The message box (`AgentMenu`) |
| `MarkPicker`, `MarkGrid` | The icon or the color of something, with a button that opens the others; the grid alone, inside a popover | A choice with words (`ChoiceSelect`) |
| `SearchField` | Every search, big or `isSmall`: over a list, in a menu, with a button that closes it (`close`) | The search of a page, in its header (`HeaderSearch`) |
| `NumberField` | A number, typed or stepped `by` some, with its `unit` | A number out of a few (`ChoiceSelect`), one along a range (`Slider`) |
| `SaveField` | A text that is saved when it is left | A form with its own Save |
| `Badge` | A short word that says a state, a count or a tag; its color is its `variant` | A state with no word (`Dot`) |
| `Dot` | A state as a color, with its words beside it or in `label`; for who asked for it in Settings, as a shape too | |
| `icons.tsx` | Every icon of the interface, in the set and the weight the person chose | The icon of a file (`FileMark`) |
| `FileMark` | The icon of a file or a folder by its name, in the set the person chose | A place that is no path |
| `ProjectTile` | A project: its picture, or its mark or letters on its color; `ProjectIcon` (`features/projects`) finds the picture its host keeps. In a list it is `isQuiet`: grey until its row is pointed at or open | |
| `WorkingRing` | The light round a project's tile (its `turning`): its agent works, waits for what it started, or just ended | The state of something at rest: its words say it |
| `GlowEdge` | The light round the edge of what works now, amber when it waits for the person | A project's tile (`WorkingRing`) |
| `ListeningHalo` (`features/dictation`) | The light outside a box that listens, thicker and faster with the voice | What works or waits (`GlowEdge`) |
| `Cut`, `CutLine` (`features/chat`) | A capsule on a line across a conversation: where it was stopped, compacted, cleared or handed to another agent | Something the person has to answer (`ApprovalCard`) |
| `ReadOnlyNote` (`features/chat`) | In the place of the message box, where nothing can be written | A box that is off for a while |
| `AccountMark` | An account: the icon the person gave it, or the mark of its agent | |
| `LineCounts` | The lines that came and went; `isQuiet` in the color of the words around it | |
| `tones.ts`, `marks.ts` | The colors and the marks a project, a host or an account can be given | The state of something (`Dot`) |
| `Tile` | The icon at the left of a row | An icon in a line of text |
| `TailscaleMark` | What goes through Tailscale | |
| `SectionLabel` | The small capitals over a figure or a group of figures; `isSection` of a `RowGroup` titles it so | The title of a group of settings (`RowGroup`) |
| `Figure`, `Figures`, `Bars`, `Meter`, `MeterWords`, `Slots` | A number with its name (`isMain` for the one that matters most), four of them in a row, columns over time (`scale` draws the lines behind them), how much is used and its number, places taken or steps done, with how the `next` one is | |
| `ShareBar`, `ShareDot` | The parts of one whole, as wide as their share; each has its dot before its figure, in the rows under it | How much of a limit is used (`Meter`) |
| `CodePanel` | Code, output or a drawing in a box with a band: what it is, a `note`, its `actions` and Copy | Code among words (`chipLook`) |
| `chipLook` | Code and links among the words of a chat | A state or a tag (`Badge`) |
| `CodeText` | Code and output, with the wrap and line numbers of Settings | |
| `CopyLine`, `QrCode` | Something to take to another device | |
| `useAsk` | A question that stops the person before something is lost; `other` offers a second way to do it, and `more` draws what words alone do not say well (a list) under the detail, in a wider dialog | |

- `FoldCard` has its slots always in the same order: mark, title, accessory, summary, and at the right alert, time and chevron.
  A button of its own goes in `action`, outside what folds, and what must be seen while it is folded goes in `footer`.
- A `FoldCard` that ended has no mark: its green tick shows for a moment and gives its place back, and only what failed or was stopped keeps one.
  With `glow` a light goes round it: the agent is in it now, or waits for the person.
- The row of the sidebar that is on screen wears the accent, or the color of its host (`index.css`); the accent is the one the person chose, the theme's, or the system's.
- A `LinkRow` with an `action` has no chevron: its button is at the end of the row, and the row opens the screen.
- `WebLink` opens only `http` and `https`: with any other address the button is not drawn and the tag is only words.
- With nothing inside yet, a `FoldCard` keeps the place of its chevron, so nothing moves when the first step comes.
- An icon is one line of `icons.tsx` with its drawing in Tabler and in Lucide; a component shadcn just wrote imports `lucide-react` and is changed to import from there.
- A `Meter` turns orange by itself from 90 %, and draws in stripes what the next reset gives back.
- What is in the bar that moves the window takes the clicks for the window unless `index.css` says otherwise: a whole `Capsule` is left out, for the light of `isWorking` is over its buttons.
- A control in a row has no box: a select, a `ModelChoice` and a skill end in the same `OpensMark`, and a field is only filled.
- `look.ts` is what the pieces are drawn with; `features/look/Look.tsx` gives it.
- `web/src/structure.test.ts` checks that a screen draws no empty state and no notice of its own, and that no piece and no screen writes a raw `<button>`, `<input>`, `<table>` or the like, and that none gives a `Button` its roundness again or makes another search.
- A `RowGroup` gives its rows the color of their line: an `Item` has a border with no color, that would hide it.
