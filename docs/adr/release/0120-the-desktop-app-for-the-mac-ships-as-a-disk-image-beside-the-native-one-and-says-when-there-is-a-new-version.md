# 0120 - The desktop app for the Mac ships as a disk image beside the native one, and says when there is a new version

- Status: accepted
- Date: 2026-12-28
- Extends: [0116](../server/0116-the-desktop-app-shows-the-web-page-over-a-carrier-web-of-its-own.md) and [0087](../app/0087-the-app-is-signed-with-the-developer-id-and-notarized.md); changes what [0119](0119-the-desktop-app-for-linux-ships-as-an-appimage-and-a-deb-and-takes-only-updates-signed-with-the-update-key.md) said of the Mac, that the app was packed for it only to try it

## Context

The desktop app does what the native Mac app does but terminals, and could only be run from a clone.
The native one needs macOS 26, and this one opens from macOS 13.

## Decision

**Each release has its disk image, for Apple Silicon and for Intel**: `Carrier-Desktop-X.Y.Z.dmg` and `Carrier-Desktop-X.Y.Z-intel.dmg`.
A job of its own makes them, with an engine inside, and signs and notarizes them with the scripts of the native app.

**It is Carrier, in a file named `Carrier Desktop.app`**.
Two `Carrier.app` cannot be in the Applications folder, and dragging one there would replace the other.
Open, its menu and its windows say Carrier.

**It asks the hardened runtime for the microphone and for compiling JavaScript**, and for nothing else.
Electron's switches to run another program's script in the place of the app are turned off, since that script would have what the person let the app do.
It is no wall against a program that already runs as the person: Chromium's debugging port still opens, and the app's own tests use it.

**It says that there is a new version and downloads it in the browser**, and the person puts it in place.

## Alternatives

- **To replace itself**, as on Linux: it is another installer to write and to try, and it waits until people use the app.
- **electron-builder's own signing and disk image**: a second way of doing what `sign-app.sh` and `make-dmg.sh` do and check.

## Consequences

- A release does not wait for this app: when it cannot be built, signed or opened, the rest is published and the app is attached later.
- Both apps can be open at once over the same Carrier folder.
