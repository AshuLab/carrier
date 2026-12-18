# Apple package

Status: spec
Source: AshuLab/carrier#2017

## Problem

The iPhone app ([its brief](iphone-app.md)) is to share the Mac app's core and pieces ([0102](../adr/design/0102-the-iphone-app-is-a-native-front-end-that-shares-the-core-and-the-pieces-with-the-macos-app.md)), and today it cannot.
`CarrierCore` and `CarrierUI` live in `macos/`, in one package that declares only macOS and whose app target brings Sparkle, WhisperKit, Mermaid and the terminal; `CarrierUI` takes its colors and fonts through AppKit (`AppTheme`, `PieceTheme`, `ScaledFont`) and has a few `NSView` pieces, and two files of `CarrierCore` run processes.
Until that changes, no iOS target can even be built, and every piece written meanwhile for the Mac may reach for AppKit again.
We will know it is fixed when `CarrierCore` and `CarrierUI` live in their own package built for macOS and iOS, the Mac app builds, tests and behaves as before on top of it, an empty iPhone app builds against it and opens in the simulator, and one local command checks iOS, so a change that breaks the iOS build is caught before it lands.

## Solution

One small epic that lands on main before any iPhone screen is built, so everything after it (the iPhone app, and whatever else goes on in the Mac app) starts from the new layout instead of colliding with it.
It runs in four steps, in this order.

**The move.** `CarrierCore` and `CarrierUI` go to `apple/`, a Swift package of their own whose `Package.swift` declares macOS 26 and iOS 27 and has no dependencies.
Their tests go with them: `CarrierCoreTests` whole, and the tests under `macos/Tests/CarrierTests/UI` that reach only `CarrierUI` become `apple/Tests/CarrierUITests`; a test that also needs the `Carrier` target stays where it is.
`macos/` keeps the Mac app, its terminal, its dependencies and its own tests, and reaches the package with `.package(path: "../apple")`.
Every path follows in the same change: `design/generate.ts` and its test (the generated Swift and the string catalog now live under `apple/`), CI's path filters (`macos-tests.yml` and `engine.yml`, which today treat everything outside `macos/` as the engine's), the build and release scripts that name the folders, and the `AGENTS.md` files and docs that link them, `CarrierUI/COMPONENTS.md` among them.
Nothing changes behavior, so the pull request is reviewed as a move: git sees renames, and the open pull requests of the component unification rebase onto it once.
The package is declared for iOS from this first step, but it only has to build for macOS yet.

**`CarrierCore` builds for iOS.** What is macOS-only in it, the files that run processes or open a terminal (`Platform/TerminalOpener.swift`, `Terminal/TerminalProcess.swift`, `Terminal/TerminalProcessSampling.swift`, and what else the iOS build names), goes behind `#if os(macOS)`.
Its callers are all in the Mac app, so nothing on the Mac changes.

**`CarrierUI` builds for iOS.** The generated tokens are already values ([0054](../adr/design/0054-the-look-the-words-and-the-apps-preferences-have-one-neutral-source-generated-for-each-front-end.md)); what turns them into colors and fonts (`AppTheme`, `PieceTheme`, `ScaledFont`) gets a side for each platform, so a piece asks for a color or a font the same way on both.
Each of the 23 files that import AppKit then goes behind `#if os(macOS)` or gets a UIKit twin in its own file, following the rule in `CarrierUI/COMPONENTS.md`.
A twin is written only for a piece the iPhone's first version draws: the theme, the buttons, the cards (FoldCard and FoldCardRow already draw with SwiftUI alone), the meters, the feedback and the animations that run while a session works.
The terminal's pieces, the dictation's and the window's stay macOS-only.

**An empty iPhone app, and iOS checked locally.** `ios/` is an Xcode project with synchronized folders, iOS 27, that depends on `apple/` and opens one screen drawn with a `CarrierUI` piece and the theme, proving both reach the phone.
CI keeps the Mac build and tests as today; iOS is checked by `apple/scripts/test-ios.sh`, which builds `apple/` for the iOS simulator, runs its tests on it and builds `ios/`, because GitHub's macOS runners have no Xcode 27 yet.

## Scope

1. The core and the pieces live in `apple/`, and the Mac app is unchanged on top of them - done when `swift test` passes in `apple/` and in `macos/`, `pnpm design:check` passes with the generated files under `apple/`, and `./build-app.sh` builds Carrier Dev and it opens as before - seam: the existing suites (`CarrierCoreTests`, `CarrierTests`, the moved `CarrierUITests`, `design/generate.test.ts`) moved, not rewritten.
2. `CarrierCore` builds for iOS - done when `xcodebuild` builds the `CarrierCore` scheme of `apple/` for `generic/platform=iOS Simulator` and `CarrierCoreTests` pass on the iOS simulator - seam: `CarrierCoreTests`, run on both platforms.
3. The theme gives colors and fonts on iOS - done when the token tests (today under `CarrierTests/UI/Tokens`, moved to `CarrierUITests` in story 1) pass on the iOS simulator as they do on the Mac - seam: those tests, which read the theme the way a piece does.
4. `CarrierUI` builds for iOS with the pieces the iPhone's first version draws - done when `xcodebuild` builds the `CarrierUI` scheme for the iOS simulator and the Mac suites still pass - no tests: no new behavior; the build is the check, and the Mac's suites guard the Mac.
5. An empty iPhone app opens - done when `ios/` builds against `apple/` and, in the simulator, shows one screen drawn with a `CarrierUI` piece in the theme's colors, with a screenshot in the pull request - no tests: an empty shell, its build is the check.
6. iOS is checked by one local command until GitHub has a runner with Xcode 27 - done when `apple/scripts/test-ios.sh` builds `CarrierCore` and `CarrierUI` for the iOS simulator, runs `CarrierCoreTests` and `CarrierUITests` on it, builds `ios/` when it exists, and fails on a change that breaks the iOS build (shown once locally, then reverted); the Mac's CI is unchanged - no tests: the script is the check.

## Decisions

- The package is `apple/`, beside `macos/` and `ios/`: one folder per platform plus the one both share ([0102](../adr/design/0102-the-iphone-app-is-a-native-front-end-that-shares-the-core-and-the-pieces-with-the-macos-app.md)).
- `apple/Package.swift` declares `platforms: [.macOS(.v26), .iOS(.v27)]` and no dependencies; the resources of `CarrierCore` (icons, brand, the string catalog) go with it unchanged.
- The platform split is written `#if os(macOS)` / `#if os(iOS)`, never `canImport(AppKit)`, and a UIKit twin lives in a file of its own, as `CarrierUI/COMPONENTS.md` says.
- SwiftUI for everything that is not the chat's feed or an always-running animation, until a measurement says otherwise (the same rule).
- The move is the first ticket and touches nothing but paths; every other ticket edits files it moves, so they all wait on it.
- `ios/` is an Xcode project, not a package: an app needs a bundle, an Info.plist and later signing; synchronized folders keep its project file from changing with every new Swift file.
- No iOS workflow for now: the `macos-26` runner tops out at Xcode 26.6 and the iOS 26.5 simulator, so it cannot build a package that declares iOS 27; iOS is checked locally with `apple/scripts/test-ios.sh` until GitHub has a runner with Xcode 27, and the workflow joins then.

**Lost:**

- *Everything in one iPhone epic* - the move would sit on the epic branch for weeks while main moves, and the person wants other work to go on over `apple/` without waiting for the app; a small epic that lands first does that with no pull request aimed at main from inside an epic and no cherry-pick.
- *The move as a direct-lane change outside any epic* - the move alone leaves the package building only for macOS; making it build for iOS is the part that needs slicing and review, and it belongs with the move.
- *Porting every `NS*` piece to UIKit now* - pieces the iPhone's first version does not draw would be written twice for nothing; they stay macOS-only until a screen needs them.
- *A TestFlight build in this epic* - signing, the privacy manifest and the permissions belong with the app that has something to show; here the simulator is enough.
- *Moving every `CarrierTests/UI` test* - some reach the `Carrier` target too; they stay in `macos/` rather than be split by hand.
- *An iOS workflow that lowers the package to the runner's iOS 26.5* - it would test something other than what ships, and its networking tests time out on the runner.
- *Lowering the package and the app to iOS 26* - GitHub could build and test it, but the iPhone app is decided on iOS 27 and its newer Liquid Glass.

## Out of scope

Any screen of the iPhone app beyond the empty one, connecting to a server from the phone, TestFlight and signing for a device, session marks on the server ([0103](../adr/sessions/0103-pins-snoozes-and-what-was-seen-are-kept-by-the-server.md)) and the server code: all in [the iPhone app](iphone-app.md).
Changing how any piece looks or behaves on the Mac.
