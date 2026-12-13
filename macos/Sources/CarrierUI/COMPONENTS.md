# Components

The components of `CarrierUI` that have been unified, one entry each.
This is their only documentation: [docs/ui.md](../../../docs/ui.md) points here and does not repeat them.

A component gets its entry when it is reviewed in the Components window, and the entry changes in the same change as the component.
An entry says what the code does today, not how it got there.

## Looking at them

Carrier Dev (`./build-app.sh` with no version) with `--fixture` or without: Window › Components.
The sidebar lists them by name, with a search; the page draws the chosen one in each variant, and the toolbar switches light and dark for that window only.
A release build does not compile the window (`#if !CARRIER_RELEASE`).
Its pages are in `Carrier/Features/Components/`; a new component is a case of `ComponentPage`.

## EmptyStateView

`Feedback/EmptyStateView.swift`.
Every "nothing here" and its loading state: a page, a panel, a card, a popover, a sidebar.
Not for a button that works or rows that are on their way (`SkeletonRow`).

```swift
EmptyStateView(icon: .folder, title: title, line: line, action: (words, run), size: .compact)
EmptyStateView(loading: title, line: line)
```

Its buttons are `CarrierButtonStyle`: `.regular` in the regular size, `.small` in the compact one.
Order: symbol, title, line, ways out, footer.
Both texts follow the app's text size.

| `size` | Where | Tile / symbol | Title | Line | Gaps (symbol, line, buttons) | Widest line |
|---|---|---|---|---|---|---|
| `.regular` | A page or a panel, centred in it | 48 / 24 | 15 semibold | 13 | 16, 8, 16 | 360 |
| `.compact` | A card, a popover, a sidebar; sized by its content | 32 / 16 | 13 semibold | 12 | 10, 4, 14 | 300 |

| Parameter | What it does |
|---|---|
| `action`, `other` | Up to two ways out; side by side, or stacked when they do not fit |
| `actionIcon`, `actionHelp` | The first button's icon and tooltip |
| `actionStyle` | A `CarrierButtonStyle.Variant`: `.secondary` (default) or `.glass` |
| `tint` | The symbol and its tile; orange or red for a problem |

Modifiers, put before any other:

| Modifier | What it does |
|---|---|
| `.media { }` | A view in the symbol's place: a tool's mark, an avatar |
| `.footer { }` | Anything under the ways out: a field, a link, an info button |
| `.untiled()` | The symbol with no tile |
| `.outlined()` | A dashed edge, for a place something can be dropped into |

The ready-made states of the app (`EmptyState`, `.noResults(query:clear:)`) are in `Carrier/Features/Sessions/EmptyStateViews.swift`.

### EmptyLine

The same state for a list inside something else, where a tile and a title would be too much: no results in a popover, a picker or a card, and a short load.
One quiet 12 pt line, centred (or `alignment: .leading` in a card of rows), with a spinner when `loading`.

```swift
EmptyLine(words)
EmptyLine(words, loading: true, alignment: .leading)
```

## CarrierButtonStyle

`Buttons/CarrierButtonStyle.swift`.
The face of a button with words or an icon: a capsule or a rounded rectangle.
Not for a row, a tile or a swatch that happens to be a button.

Every button of the app wears it, except the ones listed under [Buttons with a face of their own](#buttons-with-a-face-of-their-own).

```swift
Button("Save") {}.buttonStyle(.carrier(.primary, size: .small))
```

| Variant | For |
|---|---|
| `.primary` | The one main action of a form or a row |
| `.secondary` (default) | Every other button |
| `.ghost` | Nothing until the pointer is over it: beside a message, in a header |
| `.glass` | The main action of a header or an empty state |
| `.link` | Words in the accent, underlined, with the hand cursor under the pointer |
| `.tinted` | An action of a `NoticeCard`, in the card's colour |
| `.bare` | A label that draws itself (a row, an icon in its frame): only the fill under the pointer |

| Size | Height | Text | Icon (`size.glyph`) |
|---|---|---|---|
| `.small` (default) | 24 | 12 | 12 |
| `.regular` | 28 | 13 | 12 |
| `.large` | 34 | 15 | 14 |
| `.toolbar` | 36 | 13 | 17 |

| Option | What it does |
|---|---|
| `iconOnly` | A circle; the button needs an accessibility label |
| `trailingIcon` | A `Label`'s icon after the words instead of before them |
| `selected` | What it opens is open: an accent fill |
| `loading` | A spinner over the words, which keep their width; takes no clicks |
| `tint` | The words' colour of a `.ghost` button |
| `danger` | A `.ghost` button that turns red under the pointer |
| `corners` | `.capsule` or `.rounded`; unsaid, a capsule, and rounded for a `.ghost` icon alone |

A rounded corner is 6, 8, 10 and 10 pt from `.small` to `.toolbar`.

Danger and off are the system's: `Button(role: .destructive)` and `.disabled`.
A destructive `.glass` button is red glass.
A `.bare` button's `selected` is a neutral fill, not the accent.
`buttonWords(title, icon:)` is the label of a button whose icon may be absent.

| Size | Side padding |
|---|---|
| `.small` | 10 |
| `.regular` | 12 |
| `.large`, `.toolbar` | 16 |

The side with a `Label`'s icon gets 2 pt less.

An icon that is all a button has is drawn at `size.iconOnlyGlyph`: 14, 16, 17 and 17 from `.small` to `.toolbar`.
`IconButton` is that button with a name.
Several side by side with no capsule (a preview's header, a row under the pointer) are not a group: `.ghost` buttons with `iconOnly`, 4 pt apart.

## CarrierButtonGroup

`Buttons/CarrierButtonGroup.swift`.
Buttons that belong together, on one capsule with a hairline between each two: ‹ ›, Terminal and Files, a button and its menu.
Not for buttons that only happen to be side by side.

Used by the header's ‹ › and Terminal and Files, and by Settings' ‹ ›.
The header's Subagents and Processes capsule is built by hand (`SessionHeaderCluster`): it has a glow and popovers of its own.

```swift
CarrierButtonGroup {
    Button {} label: { Glyph(.chevronLeft, size: CarrierButtonStyle.Size.toolbar.glyph) }
    Button {} label: { Glyph(.chevronRight, size: CarrierButtonStyle.Size.toolbar.glyph) }
}
```

A segment whose button is `selected` has no hairline beside it.
Its buttons are `.ghost` of the group's size, 6 pt shorter than the group, unless one sets its own style (to be `selected`).

| Parameter | What it does |
|---|---|
| `size` | A `CarrierButtonStyle.Size`; `.toolbar` by default |
| `surface` | `.glass` (header, default), `.fill` (page or card) or `.plain` (inside something that is already a capsule) |
| `corners` | `.capsule` (default) or `.rounded`; its buttons follow, 3 pt inside |

## IconButton

`Buttons/IconButton.swift`.
A button that is an icon, with its name (accessibility and tooltip), a shortcut and the reason it is off.

| `size` | Look | Icon | For |
|---|---|---|---|
| `.mini` | 18 round, filled | 9 | Inside a chip or a line of text: take off, copy |
| `.row` (default) | 24 square | 14 | A row, a field, a sidebar's header |
| `.large` | 30 round | 16 | The window's header |
| `.bar` | 28 tall, wide | 12 | A glass strip the caller draws |
| `.toolbar` | 36 tall, wide | 17 | Beside the toolbar's own buttons |

`pressed` is for what it opened being open.
`filled` makes it a 28 pt round button with a fill at rest: the actions of a row of a page.

## ToolbarPillButton

`Buttons/ToolbarPillButton.swift`.
A word with its icon for a glass pill of the toolbar, with a count, a spinning icon or an icon of its own colour.
It is a `.ghost` `.regular` button; the caller puts the glass on it.

## CheckButton

`Buttons/CheckButton.swift`.
The button that asks again (Check again), with its checking, done and failed faces in one place so nothing beside it moves.
`skin` picks its `CarrierButtonStyle`: `.capsule` is secondary, `.text` ghost, `.toolbar` a ghost of `.regular` size.

## Buttons with a face of their own

These are not on `CarrierButtonStyle`, because what they draw is the control.

| Where | What |
|---|---|
| `Features/Dictation/DictationButton.swift` | The microphone, with its level and spinner |
| `Features/Usage/ContextUsageButton.swift` | The context ring |
| `Features/Settings/KeybindingsTab.swift` | A key cap |
| `Features/Onboarding/OnboardingThemeStrip.swift`, `Selects/ThemeGallery.swift` | A theme's tile |
| `Selects/SelectButtonStyle.swift` | The face of a select |
| `Rows/RestoreIcon.swift` | `RestoreButton`, the ↺ of something modified |
| `Features/Chat/BackgroundSegment.swift` | The header's counts |

Rows, cards, swatches, chips and disclosure headers that are pressed use `.plain` or their row's own style.
