# Components

The catalog of the unified components of `CarrierUI`: which one to use, and what its code does not tell.
Variants, parameters and sizes are in the code and drawn in the Components window, so they are not repeated here.
Keep it that way: an entry gets a line only for what reading the component would not say.

Carrier Dev (`./build-app.sh` with no version) has the window at Window › Components; a release build does not.
A new component gets a page there (`ComponentPage`, in `Carrier/Features/Components/`) and a row below.

| Component | Use it for | Not for | Reference |
|---|---|---|---|
| `EmptyStateView` | Nothing to show, or its content on its way | A button that works, rows on their way (`SkeletonRow`) | [shadcn Empty](https://ui.shadcn.com/docs/components/base/empty) |
| `EmptyLine` | The same, for a list inside a popover, a picker or a card, and a short load | A page or a panel | |
| `CarrierButtonStyle` | Every button with words or an icon | A row, a tile or a swatch that is pressed (`.plain` or its row's style) | [shadcn Button](https://ui.shadcn.com/docs/components/base/button) |
| `IconButton` | A button that is only an icon: it asks for the name an icon needs | | |
| `ToolbarPillButton`, `CheckButton` | A word on a glass pill of the toolbar; asking again (Check again) | | |
| `CarrierButtonGroup` | Buttons that belong together (‹ ›, a button and its menu) | Buttons that only happen to be side by side | [shadcn Button Group](https://ui.shadcn.com/docs/components/base/button-group) |
| `AlertView` | Everything the app tells the person: notices, banners, problems | Nothing to show, a word that goes away (`Toast`), something that happened to a conversation (`ContextCutDivider`), a question that stops the app (the system's `.alert`) | [shadcn Alert](https://ui.shadcn.com/docs/components/base/alert) |

The references are the model for spacing, type and variants, not a rule: where the code differs, the code is right.

## EmptyStateView

- Its modifiers (`.media`, `.footer`, `.untiled`, `.outlined`) go before any other modifier.
- The app's ready-made states are in `Carrier/Features/Sessions/EmptyStateViews.swift`: look there first.

## Buttons

- Off and destructive are the system's: `.disabled` and `Button(role: .destructive)`. `danger:` is only a `.ghost` button that turns red under the pointer.
- An `iconOnly` button needs an accessibility label.
- In a `CarrierButtonGroup` a button sets no style, except to be `selected`.
- The header's Subagents and Processes capsule is built by hand (`SessionHeaderCluster`): it has a glow and popovers of its own.
- These are not on `CarrierButtonStyle`, on purpose, because what they draw is the control: `DictationButton`, `ContextUsageButton`, the key cap of `KeybindingsTab`, the theme tiles (`OnboardingThemeStrip`, `ThemeGallery`), `SelectButtonStyle`, `RestoreButton` and the header's counts (`BackgroundSegment`).

## AlertView

- Only what sits over the message box is glass, and the container says so (`.environment(\.alertSurface, .glass)`), never each alert.
- Its modifiers go before any other modifier.
- A problem in a session or a new one is `ProblemNotice`, a refused send `FailureBannerView`: they hold the words and nothing of the look.
