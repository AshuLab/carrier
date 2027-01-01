# A Live Activity of a Mac app, tried on a real Mac

Date: 2027-01-01.
Ticket: [#2349](https://github.com/AshuLab/carrier/issues/2349), for the spec [Fleet shows as a Live Activity on the Mac](../specs/fleet-live-activity.md).

**In short**: it works, with one limit that matters: macOS lets an app start an activity only while one of its windows is on screen.
Two things could not be tried: a Developer ID signature, and what happens at eight hours.

## How it was tried

A MacBook Pro with a Dynamic Island (Mac17,13), macOS 27.3.1, Xcode 27.3.
Not Carrier Dev but a smaller app made for this, with made-up epics and no Carrier data: an AppKit app that starts, updates and ends one activity on command, and a widget extension that draws it.
A second copy with another identifier played the other app.
The code was thrown away.

## The six questions

### 1. Signing and entitlements

- Signed ad hoc, inside out (the extension, then the app), it runs, and `codesign --verify --deep --strict` passes.
- The extension needs `com.apple.security.app-sandbox`. Without it the request succeeds and the island stays empty, with no error for the app.
- The app needs no entitlement, only `NSSupportsLiveActivities` in its `Info.plist`.
- No Xcode project is needed: `swiftc` built the extension with `-parse-as-library -application-extension` and `_NSExtensionMain` as its entry point, and the `.appex` was put together by hand.
- The app must be where LaunchServices registers it. From `/tmp` the request failed with `unsupportedTarget`; from `~/Applications` it worked.
- **Not answered**: a Developer ID signature, notarized and downloaded. This Mac has no signing certificate.

### 2. Starting from behind

| The app | Starting |
| --- | --- |
| In front | works |
| Behind, with a window in view | works |
| Behind, with its window wholly covered by others | works |
| Window minimized | fails, `visibility` |
| App hidden | fails, `visibility` |
| Window closed, or only a menu bar item | fails, `visibility` ("Requester is not foreground") |

Once started, updating and ending work from behind and with the window closed.
A window in another space or under a full-screen app was not tried.

### 3. Eight hours

**Not answered**: no activity was left that long.
What is known is that a new one cannot start without a window on screen, so an activity the system ends may not be replaced at once.

### 4. The room

- Closed, `Build 3/5`, `3 … Review 2` and `Needs you` fit beside the mark.
- Open, the content measured 252 points wide, much narrower than the mockups (376).
- There, the names of the six steps only fit at 9 points, and the person who tried it found the view too small.
- With the title at 19 points, the line at 15, the button at 16 and only the current step named, at 14, it fits and reads well.

### 5. With another app

- With two activities both apps go to their minimal form: one stays in the island and the newer one is a bubble at its right. Music does the same to Carrier.
- The minimal form is all that is left, so without the mark nothing says whose it is. The mark and a `!` fit in it; the mark and `3/5` do not, and `3/5` alone does.
- Only the case where Carrier's was there first was tried.

### 6. Clicks, and opening by itself

- A click on the closed activity opens it, and a button in it opens its address in the app, with the app behind and no window. The address of the activity itself (`widgetURL`) also arrived.
- An update with an alert opens the activity by itself for a few seconds, then it closes.

## Also seen

- An app that quits without ending its activity, or is killed, leaves it in the island. The next launch finds it in `Activity.activities` and can end it.
- macOS kept drawing with the old extension after it was replaced, until its process ended and the version changed.
- Not tried: a Mac without a Dynamic Island, an Intel Mac, VoiceOver.
