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
Not for a button that works, rows that are on their way (`SkeletonRow`) or one line in a menu that says nothing matches.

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

## CarrierButtonStyle

`Buttons/CarrierButtonStyle.swift`.
The face of a button with words or an icon: a capsule or a rounded rectangle.
Not for a row, a tile or a swatch that happens to be a button.

Status: only the empty states use it; elsewhere the older button styles and pieces are still in place.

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
| `corners` | `.capsule` or `.rounded`; unsaid, a capsule, and rounded for a `.ghost` icon alone |

A rounded corner is 6, 8, 10 and 10 pt from `.small` to `.toolbar`.

Danger and off are the system's: `Button(role: .destructive)` and `.disabled`.
A destructive `.glass` button is red glass.

| Size | Side padding |
|---|---|
| `.small` | 10 |
| `.regular` | 12 |
| `.large`, `.toolbar` | 16 |

The side with a `Label`'s icon gets 2 pt less.

An icon that is all a button has is drawn at `size.iconOnlyGlyph`: 14, 16, 17 and 17 from `.small` to `.toolbar`.
Several side by side with no capsule (a preview's header, a row under the pointer) are not a group: `.ghost` buttons with `iconOnly`, 4 pt apart.

## CarrierButtonGroup

`Buttons/CarrierButtonGroup.swift`.
Buttons that belong together, on one capsule with a hairline between each two: ‹ ›, Terminal and Files, a button and its menu.
Not for buttons that only happen to be side by side.

Status: no screen uses it yet; the header's groups are still built by hand.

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
