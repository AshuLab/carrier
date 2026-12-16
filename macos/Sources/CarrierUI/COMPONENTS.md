# Components

The catalog of the components of `CarrierUI` that the Components window draws: which one to use, and what its code does not tell.
Variants, parameters and sizes are in the code and drawn in the Components window, so they are not repeated here.
Keep it that way: an entry gets a line only for what reading the component would not say.

Carrier Dev (`./build-app.sh` with no version) has the window at Window › Components; a release build does not.
A new component gets a page there (`ComponentPage`, in `Carrier/Features/Components/`) and a row below.

| Component | Use it for | Not for |
|---|---|---|
| `CarrierButtonStyle` | Every button with words or an icon | A row, a tile or a swatch that is pressed (`.plain` or its row's style) |
| `CarrierButtonGroup` | Buttons that belong together (‹ ›, a button and its menu) | Buttons that only happen to be side by side |
| `EmptyStateView` | Nothing to show, or its content on its way; `EmptyLine` for a list inside a popover, a picker or a card | A button that works, rows on their way (`SkeletonRow`) |
| `SettingsGroup` | A titled group of rows of Settings | A card inside another card (`card: false`) |
| `Avatar`, `AvatarGroup` | Who or what a thing is, on its own: a project, a bot, an account, a provider, a server, a tile at the left of a row; several that are one, as a group | A mark in a line of text or a menu (`AccountMark`), a file's type (`FileIconView`), a state (`Disc`) |
| `AlertView` | Everything the app tells the person: notices, banners, problems | Nothing to show, a word that goes away (`Toast`), something that happened to a conversation (`ContextCutDivider`), a question that stops the app (the system's `.alert`) |
| `Badge` | A short word that says a state, a count or a tag: every capsule of the app, with content of its own through the slot | A pull request in a line (`PullRequestChip`), a button on glass (`ToolbarPillButton`) |

## CarrierButtonStyle and CarrierButtonGroup

- Off and destructive are the system's: `.disabled` and `Button(role: .destructive)`. `danger:` is only a `.ghost` button that turns red under the pointer.
- An `iconOnly` button needs an accessibility label.
- In a group a button sets no style, except to be `selected`.

## EmptyStateView

- Its modifiers (`.media`, `.footer`, `.untiled`, `.outlined`) go before any other modifier.
- The app's ready-made states are in `Carrier/Features/Sessions/EmptyStateViews.swift`: look there first.

## SettingsGroup

- What is wrong with a field is its row's `problem`; a save that failed is the group's `.problem`. A word about the group is its `footer`. None of the three gets a card of its own.
- Only in a form (every Settings page but Projects) is the `.below` button at the right of the footer.

## AlertView

- Only what sits over the message box is glass, and the container says so (`.environment(\.alertSurface, .glass)`), never each alert.
- Its modifiers go before any other modifier.
- A problem in a session or a new one is `ProblemNotice`, a refused send `FailureBannerView`: they hold the words and nothing of the look.

## Badge

- Its colour is a `BadgeTone`, never a `Color`: a view that needs a new colour for a state adds a tone (and `BadgeToneTests` checks its contrast), it does not tint a badge by hand.
- The pieces of a sidebar row (`HostPill`, `SessionProcessMark`, `SessionWorkPill`, a count) are `.subtle` or `.ghost` badges: they read `rowState` and need nothing from the caller.
- Content that is not a word (a model with its account's mark, a tag with its ×, a branch in code font) goes in the slot, never in a capsule of its own.
- A tone that comes from a model's own enum (a verdict, a review chip) is mapped to a `BadgeTone` in the view's file.
- A badge that is a button is the label of a plain `Button`, with an `accessibilityLabel` that says what it does.

## Avatar

- An identity standing alone is an `Avatar`; a glyph in a line of text or a menu is an `AccountMark` or a `ProviderMark`. A new tile at the left of a row is an `Avatar` of the scale (`.md` 32 or `.lg` 38), not a rounded rectangle drawn with `Tokens.Radius.tile`.
- Its colour is a fill, never a foreground drawn by hand: `.neutral` for a mark in the text colour, `.tone` for a state's colour (contrast kept), `.color` or `.glass(c)` for a colour with white in it (`c` must keep 4.5:1 with white, as `ProjectIcon.palette` does).
- A corner is a `badge`, which sits on the edge of the shape; do not offset an overlay by hand, it lands outside a circle.
- A group's label says who is in it; its avatars do not say it one by one.
