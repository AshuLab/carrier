# apple

The Swift package the native apps share: `CarrierCore` (the core: clients, rules, what a view shows) and `CarrierUI` (the pieces).
It declares macOS 26 and iOS 27 and has no dependencies; `CarrierCore` builds and tests for both, `CarrierUI` only for macOS yet.
`macos/` reaches it with `.package(path: "../apple")`; where the layers and areas are told is [`macos/AGENTS.md`](../macos/AGENTS.md#packages-and-the-tree), how the pieces look is [ui](../docs/ui.md).

## Build and test

From `apple/`: `swift build --build-tests --build-system swiftbuild`, then `swift test --build-system swiftbuild`.
`CarrierCore` for the iPhone, from `apple/`: `xcodebuild -scheme CarrierCore -destination 'generic/platform=iOS Simulator' build`, and `xcodebuild test -scheme CarrierCore -destination 'platform=iOS Simulator,name=iPhone 18 Pro,OS=27.3'` (that scheme is `.swiftpm/xcode/xcshareddata/xcschemes/CarrierCore.xcscheme`, which runs the tests serially).
What only the Mac can do (running a process, `NSImage`) is behind `#if os(macOS)`, and so is the test of it.
The app's own tests, the structure rules and the dev build are run from `macos/` ([README](../macos/README.md)); `macos/scripts/check-structure.sh` reads the sources here too.

## Tree

- `Sources/CarrierCore/<Area>/`, `Sources/CarrierUI/`: the two targets. The generated files (`*.generated.swift`, `Resources/Localizable.xcstrings`) are written by `pnpm design`; never edit them by hand.
- `Tests/CarrierCoreTests` and `Tests/CarrierUITests`: Swift Testing. A test that also needs the `Carrier` target lives in `macos/Tests/CarrierTests`.
- `Tests/Fixtures`: the contract fixtures, JSON the engine's TypeScript tests write with `UPDATE_FIXTURES=1 pnpm test` and the Swift tests of both packages decode; `macos/build-app.sh` bundles them for `--fixture`.
- A test finds the fixtures, the sources and the repository root with `testPaths()` (`TestPaths.swift` of `CarrierCoreTests`), never by climbing from `#filePath`.

## CarrierUI

Its own target, which depends on `CarrierCore` only: the pieces of [ui](../docs/ui.md), which cannot name a type of the app's `Carrier/Features/`, `Carrier/App/` or `Carrier/Platform/`: the compiler refuses it. A piece is `public` (its type, its initializer and what the app calls); the words it says come from `CarrierCore` through `Copy`, so it ships no resource bundle of its own.
Text size and accent reach every view through the environment, never a static: `.scaledFont(...)` for a size, `.tint` or `pieceTheme.accent` for the accent, set by `.themed()` at each window's root; `Font.scaled` and the static accent are gone.
