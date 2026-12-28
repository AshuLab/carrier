# 0119 - The desktop app for Linux ships as an AppImage and a .deb, and takes only updates signed with the update key

- Status: accepted, not released yet
- Date: 2026-12-26
- Extends: [0116](../server/0116-the-desktop-app-shows-the-web-page-over-a-carrier-web-of-its-own.md) and [0022](0022-the-app-updates-itself-with-sparkle-and-the-engine-through-homebrew.md)

## Context

The desktop app ran only from a clone.
Linux has no single way to install an app, and Electron has no updater there.
`electron-updater` has one, but on Linux it checks a download only against the list it came with: whoever can change the release changes both.

## Decision

**Two installers for each architecture, made by electron-builder**: an AppImage, one file that runs anywhere, and a `.deb`.
On Ubuntu 24.04 and later the `.deb` is the one to offer: it brings the AppArmor profile that Chromium's sandbox needs there, and an AppImage cannot.
The app never turns the sandbox off to open.

**The app carries its Carrier inside and runs it from a copy**, in `desktop/programs/<version>` of the Carrier folder.
The sessions go on when the app ends, and the files of an AppImage go away with it.
The copy of the version before stays, because a service at work may be running from it.

**That Carrier gets the PATH of the person's shell**, asked with a time limit, as the Mac app does.
Without it `claude`, `codex`, `git` and `gh` are not found when the app opens from a menu.

**An update is taken only with a signature of our update key**, the one the Mac app's updates have.
It signs the version and the hash of each file, so an older signed file cannot be given as a new one.
The signature is a line more in the list electron-updater reads, checked before the download, and the file is hashed again before it is installed.

**An update replaces the program, and the services when nothing works in them**, by the rules of the Mac app.
An AppImage is replaced by renaming the new file over it.
A `.deb` is installed by `apt-get` through `pkexec`, where the system asks for the person's password.

**The person decides as on the Mac**: look by itself, install by itself, and how many days to wait.

## Alternatives

- **Flatpak or Snap**: their sandbox keeps the app from the agents, the repositories and the shell of the person.
- **A repository for apt**: a server and a key more to look after, for what the app does by itself.
- **The updater's own install step**: it blocks the app while it installs a `.deb`, and opens an AppImage before the old one has ended.
- **A key only for Linux**: one more secret to lose, with the same people behind it.

## Consequences

- Losing the update key leaves the installed apps of both systems without updates.
- Each version kept costs its size on the disk, twice at most.
- The macOS app stays the native one: this app is packed for a Mac only to try it.
