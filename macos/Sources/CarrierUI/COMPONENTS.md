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
| `AlertView` | Everything the app tells the person: notices, banners, problems | Nothing to show, a word that goes away (`Toast`), something that happened to a conversation (`ContextCutDivider`), a question that stops the app (the system's `.alert`) |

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
