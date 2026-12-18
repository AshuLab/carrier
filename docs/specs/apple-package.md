# Apple package

Status: sharpening

## Problem

The iPhone app ([its brief](iphone-app.md)) is to share the Mac app's core and pieces ([0102](../adr/design/0102-the-iphone-app-is-a-native-front-end-that-shares-the-core-and-the-pieces-with-the-macos-app.md)), and today it cannot.
`CarrierCore` and `CarrierUI` live in `macos/`, in one package that declares only macOS and whose app target brings Sparkle, WhisperKit, Mermaid and the terminal; `CarrierUI` takes its colors and fonts through AppKit (`AppTheme`, `PieceTheme`, `ScaledFont`) and has a few `NSView` pieces, and two files of `CarrierCore` run processes.
Until that changes, no iOS target can even be built, and every piece written meanwhile for the Mac may reach for AppKit again.
We will know it is fixed when `CarrierCore` and `CarrierUI` live in their own package built for macOS and iOS, the Mac app builds, tests and behaves as before on top of it, an empty iPhone app builds against it and opens in the simulator, and CI builds both, so nothing that breaks the iOS build can land.

## Direction

One epic, small, that lands on main before any iPhone screen is built, so everything after it (the iPhone app, and whatever else is going on in the Mac app) starts from the new layout instead of colliding with it.

- **The move**, one ticket: `CarrierCore`, `CarrierUI` and their tests go to `apple/`, a Swift package for macOS and iOS; `macos/` keeps the Mac app, its terminal and their dependencies and depends on `apple/`; the paths follow (CI's filters, `design/generate.ts` and the generated files, the build scripts that name them, the AGENTS files and the docs that link them). No behavior changes, so it is reviewed as a move. It goes first, since every other ticket edits files it moves.
- **`CarrierCore` builds for iOS**: what is macOS-only in it (the two files that run processes, the terminal's) is kept behind `#if os(macOS)`.
- **`CarrierUI` builds for iOS**: the generated tokens are already values ([0054](../adr/design/0054-the-look-the-words-and-the-apps-preferences-have-one-neutral-source-generated-for-each-front-end.md)); what turns them into colors and fonts gets a platform side for each, and each `NS*` piece goes behind `#if os(macOS)` or gets its UIKit twin, following the rule in `CarrierUI/COMPONENTS.md`. A piece the iPhone will not use in its first version (the terminal's, the dictation's, the window's) may stay macOS-only behind `#if`, rather than be ported for nothing.
- **An empty iPhone app**: `ios/`, an Xcode project with synchronized folders, iOS 27, that depends on `apple/` and shows one screen drawn with a `CarrierUI` piece and the theme, proving both reach the phone.
- **CI builds both**: the Mac build and tests as today, plus the `apple/` package and the `ios/` app for iOS, so a change that breaks either is stopped.

`to-tickets` cuts the middle two into as many tickets as they need; the move is first and the empty app last.
FoldCard and FoldCardRow, the first pieces of the component unification, are already in `CarrierUI` and draw with SwiftUI alone; the unification's next pull requests rebase onto the move once (git follows the renames), which is why the move goes first and merges quickly.

**Lost along the way:**

- *Everything in one iPhone epic* - the move would sit on the epic branch for weeks while main moves, and the person wants other work to go on over `apple/` without waiting for the app; a small epic that lands first does that with no pull request aimed at main from inside an epic and no cherry-pick.
- *The move as a direct-lane change outside any epic* - the move alone leaves the package building only for macOS; making it build for iOS is the part that needs slicing and review, and it belongs with the move.
- *Porting every `NS*` piece to UIKit now* - pieces the iPhone's first version does not draw would be written twice for nothing; they stay macOS-only until a screen needs them.
- *A TestFlight build in this epic* - signing, the privacy manifest and the permissions belong with the app that has something to show; here the simulator is enough.

## Out of scope

Any screen of the iPhone app beyond the empty one, connecting to a server from the phone, TestFlight and signing for a device, session marks on the server ([0103](../adr/sessions/0103-pins-snoozes-and-what-was-seen-are-kept-by-the-server.md)) and the server code: all in [the iPhone app](iphone-app.md).
Changing how any piece looks or behaves on the Mac.
