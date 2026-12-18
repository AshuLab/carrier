# 0103 - Pins, snoozes and what was seen are kept by the server

- Status: accepted
- Date: 2026-12-18

## Context

The macOS app keeps three marks of a session in its own preferences: whether it is pinned (`sidebar.pinned`), until when it is snoozed (`sidebar.snoozed`) and what of it was seen (`sessions.seen`, which turns a finished turn into "Done" until it is opened), keyed by host and session since [0077](../server/0077-a-session-is-named-by-its-host-and-its-id.md).
With one front-end on one Mac that was enough.
An iPhone app ([0102](../design/0102-the-iphone-app-is-a-native-front-end-that-shares-the-core-and-the-pieces-with-the-macos-app.md)) and a second Mac reaching the same server would each keep their own: a session pinned on the Mac would not be pinned on the phone, one snoozed on the phone would come back on the Mac, and a turn already read on the Mac would read "Done" again on the phone.

## Decision

The sessions service keeps the marks of each of its sessions (pinned, snoozed until a time, the last thing seen) as part of the session, answers them with the list, says when one changes as it says any other change ([0076](../server/0076-the-sessions-service-pushes-change-notices-and-the-client-pulls-the-state.md)), and takes requests to set them.
Every front-end reads and writes them there; the macOS app stops keeping them in its preferences, and what it kept is not carried over.
The marks are the person's, one set per server, not one per device.

## Alternatives considered

Keeping them on each device: the simplest, and the phone and the Mac disagree about the same session.
Syncing the devices' preferences through iCloud: the server stays out of it, but it ties Carrier to an Apple account, a server shared through another device would not follow, and two devices writing at once need a merge the server already has a place for.

## Consequences

Pinning, snoozing or opening a session costs a request to its host, and does nothing on a host that does not answer, where it is told rather than kept for later.
A snooze wakes up by the server's clock, and the app shows it back when the server says so.
The marks die with the session, on the server, instead of lingering in a preference.
The person loses the pins, snoozes and seen marks the Mac app holds today, once, which [the brief](../../specs/iphone-app.md) accepts.
