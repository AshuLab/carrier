# 0102 - The iPhone app is a native front-end that shares the core and the pieces with the macOS app

- Status: accepted
- Date: 2026-12-18

## Context

The person wants to follow and answer their sessions from an iPhone when they are away from the Mac ([the brief](../../specs/iphone-app.md)).
The server can already be reached from another device over Tailscale ([0068](../server/0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md), [0072](../server/0072-a-device-of-the-owners-own-tailscale-account-needs-no-token-and-every-other-way-in-keeps-it.md)), and it refuses a browser (a request with an `Origin` is a 403), so that no page can drive the machine.
The macOS app is three targets by layer ([0052](0052-the-macos-app-is-split-into-three-targets-by-layer-and-each-target-by-area.md)): `CarrierCore` (data, connections, the models of a conversation) is almost plain Foundation, the design tokens are generated as values ([0054](0054-the-look-the-words-and-the-apps-preferences-have-one-neutral-source-generated-for-each-front-end.md)), and `CarrierUI` draws with SwiftUI but takes its colors and fonts through AppKit (`AppTheme`, `PieceTheme`, `ScaledFont`) and has a few `NSView` pieces, mostly the animations that run all the time.
All three live in `macos/`, in one package whose app target also brings Sparkle, WhisperKit, Mermaid and the terminal.
The person wants first-rate performance and the platform's own look, and the component unification under way is putting the chat's pieces into `CarrierUI`.

## Decision

We build the iPhone app as a native front-end (iOS 27, iPhone only, SwiftUI with UIKit where measured too slow) that reaches servers only through the remote connection, like the macOS app reaches a remote host.
`CarrierCore` and `CarrierUI` move from `macos/` into one Swift package, `apple/`, built for macOS and iOS; `macos/` keeps the Mac app and its terminal and depends on it, and `ios/` is an Xcode project that depends on it too.
A piece of `CarrierUI` is SwiftUI with no `NS*`; what must draw natively for speed (the chat's feed, the animations that run all the time) is one shared file with the API and values plus `Name+AppKit.swift` and `Name+UIKit.swift` behind `#if os(...)`.
The iPhone app has no Settings of a server: each server is configured on itself, and the phone keeps only its list of servers, how each looks to it, and its own lock.

## Alternatives considered

A web front-end, or a wrapper such as a PWA or React Native: the remote connection refuses browsers on purpose, a wrapper would reuse nothing of `CarrierCore`, and neither gives the platform's look and speed the person asks for.
An iPhone UI of its own that shares only `CarrierCore`: every piece drawn twice, drifting apart from the Mac's with every change; the unification would have to be done twice.
Native AppKit and UIKit for every piece: written twice for no gain where nothing runs all the time.
Adding `ios/` beside `macos/` and depending on the package as it is: the phone would depend on a folder named for the Mac whose package drags in the Mac's own dependencies.
Moving every Apple folder, the Mac app included, under `apple/`: it also moves the Mac's build, signing, notarization and release scripts, for nothing the phone needs.

## Consequences

Every change to `CarrierCore` and `CarrierUI` has to build for both platforms, and a piece that reaches for AppKit breaks the iPhone build; CI builds both.
The move touches every Swift path in the repo (CI filters, `design/generate.ts`, the AGENTS files) and collides with any open Swift branch, so it is done once, after the unification lands, and merged quickly.
The iPhone app ships through TestFlight by hand, apart from the release workflow, and states the lowest protocol it speaks; it can fall behind a server or run ahead of one, and says so instead of guessing.
Push notifications are not part of this: the app keeps what tells it something changed apart from the screens, so they can be added later.
