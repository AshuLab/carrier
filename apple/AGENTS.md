# apple

The Swift package the native apps share: `CarrierCore` (the core: clients, rules, what a view shows) and `CarrierUI` (the pieces).
It declares macOS 26 and iOS 27 and has no dependencies; both targets build and test for both.
`macos/` reaches it with `.package(path: "../apple")`; where the layers and areas are told is [`macos/AGENTS.md`](../macos/AGENTS.md#packages-and-the-tree), how the pieces look is [ui](../docs/ui.md).

## Build and test

From `apple/`: `swift build --build-tests --build-system swiftbuild`, then `swift test --build-system swiftbuild` (CI runs the tests as `scripts/test-ci.sh`, the same with a watchdog that samples and kills a hung run).
`CarrierCore` for the iPhone, from `apple/`: `xcodebuild -scheme CarrierCore -destination 'generic/platform=iOS Simulator' build`, and `xcodebuild test -scheme CarrierCore -destination 'platform=iOS Simulator,name=iPhone 18 Pro,OS=27.3'` (that scheme is `.swiftpm/xcode/xcshareddata/xcschemes/CarrierCore.xcscheme`, which runs the tests serially).
`CarrierUI` the same with `-scheme CarrierUI` (`.swiftpm/xcode/xcshareddata/xcschemes/CarrierUI.xcscheme`, serial too).
Before a change touching `apple/` or `ios/` lands, run `apple/scripts/test-ios.sh` from anywhere in the clone: it builds and tests both schemes on the newest iOS 27 simulator and builds the iPhone app once `ios/` exists.
There is no iOS workflow yet, so this script is the only iOS check.
What only the Mac can do (running a process, `NSImage`) is behind `#if os(macOS)`, and so is the test of it.
The app's own tests, the structure rules and the dev build are run from `macos/` ([README](../macos/README.md)); `macos/scripts/check-structure.sh` reads the sources here too.

## Tree

- `Sources/CarrierCore/<Area>/`, `Sources/CarrierUI/`: the two targets. The generated files (`*.generated.swift`, `Resources/Localizable.xcstrings`) are written by `pnpm design`; never edit them by hand.
- The Fleet activity, the Mac app's Live Activity: what it shows and when is in `CarrierCore/Fleet/FleetActivity*.swift`, its views in `CarrierUI/Epics/FleetActivityViews.swift`, which the Mac's widget extension draws ([fleet-activity](../docs/macos/fleet-activity.md)).
- `Tests/CarrierCoreTests` and `Tests/CarrierUITests`: Swift Testing. A test that also needs the `Carrier` target lives in `macos/Tests/CarrierTests`.
- `Tests/Fixtures`: the contract fixtures, JSON the engine's TypeScript tests write with `UPDATE_FIXTURES=1 pnpm test` and the Swift tests of both packages decode; `macos/build-app.sh` bundles them for `--fixture`.
- A test finds the fixtures, the sources and the repository root with `testPaths()` (`TestPaths.swift` of `CarrierCoreTests`), never by climbing from `#filePath`.

## CarrierUI

Its own target, which depends on `CarrierCore` only: the pieces of [ui](../docs/ui.md), which cannot name a type of the app's `Carrier/Features/`, `Carrier/App/` or `Carrier/Platform/`: the compiler refuses it. A piece is `public` (its type, its initializer and what the app calls); the words it says come from `CarrierCore` through `Copy`, so it ships no resource bundle of its own.
Text size and accent reach every view through the environment, never a static: `.scaledFont(...)` for a size, `.tint` or `pieceTheme.accent` for the accent, set by `.themed()` at each window's root; `Font.scaled` and the static accent are gone.

On the iPhone `CarrierUI` has what is plain SwiftUI and the theme, which has a side per platform in a file of its own (`AppTheme`, `PieceTheme` and `ScaledFont`, each with a `+macOS.swift` and a `+iOS.swift`): a piece asks for a color or a font with the same call on both (`Color(pair)`, `.codeFont`, `UIFont.code` where the Mac has `NSFont.code`).
The icons have a side per platform too: `IconImages`, `ProviderMark` and the type `PlatformImage` (`NSImage` or `UIImage`) are in `+macOS.swift` and `+iOS.swift` files, and a piece draws an image with `Image(platform:)`.
`UIImage` does not read SVG, so on the iPhone `SVGImage` draws the bundled files itself, in black, as a template: only what `SVGSupport` lists (the shapes, the path commands and the presentation attributes the icon sets, the provider marks and Carrier's mark use), which the renderer switches over.
`SVGSupportTests` runs on both platforms and walks every bundled SVG of those sets, failing with the file and the element, attribute or command the renderer does not read; a new SVG that needs more (a gradient, a clip, a transform) needs `SVGImage` and `SVGSupport` taught first (`IconImagesTests` draws every bundled icon).
The animations (`Shimmer`, `Twinkle`, `GlowEdge`, `Sweep`, `SkeletonBar`/`SkeletonRow`, `SpinningRing`, `SpinningGlyph`, `WorkingRing`) have both sides, each in a file of its own (`GlowEdge+macOS.swift`, `GlowEdge+iOS.swift`): a layer-backed `NSView` or `UIView` with Core Animation layers, one SwiftUI call on both.
On the Mac a window is seen by `WindowVisibility`; on the iPhone by `SceneVisibility`, which is the window being on screen and its scene not in the background, and a view that leaves the window stops too.
What stays `#if os(macOS)` is AppKit itself, each file with a `// macOS only:` comment that says why: the `+macOS.swift` sides, the window's pieces (`WindowDragArea`, `WindowHeader`, `WindowVisibility`, `HoverCard`, `ImagePreview`, `MiddleClickModifier`), the file explorer (`FileIconView`, `FileIconImages`, `FileList`, `FileTree`) and `BrandLogo` with `ServerBlock`, which draws it.
The approvals (`Approvals/`: `ApprovalCardView`, `ApprovalDecidedView`, `Color.attention` and `conversationHeight`) build on both; only the ⌃ keys, ⎋, ⌘↩ and the hover are `#if os(macOS)`, and a row is at least 44 pt on the iPhone (`fingerTall`).
`CodeBlockView`, `CodeView` and `FileDiffView` build on both: the clipboard (`copyToPasteboard`) and the image's name for VoiceOver have a side per platform, Copy shows on hover on the Mac and always on the iPhone (44 pt), and `CodeBlockView(language:file:code:)` (`CodeBlockRuns.swift`) is the one way an area makes a block.
The feed's cuts (`Feed/`: `ContextCutDivider`, `AgentSwitchDivider`, `CutEntrance`) and `ProviderIdentityStore` build on both, and so do its views of the agent's work (`Feed/`: `ChatToolGroupView` with `ToolGroupSteps` and `ToolGroupParts`, `KindChipView`, `DelegationCard`, `HandBackRow`, `PreparationGroupView`, `DiffView` and `FailureBannerView`; on the phone also `PhoneCallDetail+iOS` for a step opened and `SubagentRowView+iOS` for a subagent with its steps) with what they read from the environment (`FeedEnvironment.swift`: `FeedActions`, `workingHost`, `feedRowId`; `WorkState` is `CarrierCore`'s, in `FeedItems.swift` with `FeedWorking`): what a tap does comes in through `FeedActions`' values, `HandBackRow` takes the area's markdown as a closure, and Reduce Motion is read by `ReduceMotion+macOS.swift` and `ReduceMotion+iOS.swift`; a cut's error opens in the code block the caller gives (`errorBlock`), since the block's wrapper is the area's.
The iPhone's markdown (`Feed/`, `#if os(iOS)`: `PhoneMarkdownView`, `PhoneMarkdownStyle`, `PhoneText` and `PhoneMarkdownMemory`) is its own: it makes `NSAttributedString`s for TextKit 2 text views from `markdownBlocks`, and `PhoneMarkdownTests` holds what each block becomes.
Everything else, the cards, `StateGlyph`, `RollingTitle` and `ProjectIcon` with its `WorkingRing`, builds on both.
Use `#if os(macOS)` and `#if os(iOS)`, never `canImport(AppKit)`, and gate the smallest unit that does not build: a modifier, a function, a file.
