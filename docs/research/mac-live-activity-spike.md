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
- Tried again on 2027-01-01 with the real Carrier Dev ([#2351](https://github.com/AshuLab/carrier/issues/2351)): SwiftPM stamps both binaries with a minimum of 26.0 and `sdk 26.0`, though it compiles with the SDK 27.3, and macOS 27.3.1 starts the activity and draws it all the same.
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
- Open, macOS made the view between 240 and 274 points wide, by its content; the mockups had 376.
- There, the names of the six steps only fit at 9 points, and the person who tried it found the view too small, and then too close to the corners.
- What they accepted is [below](#the-open-view-the-baseline).

### 5. With another app

- With two activities both apps go to their minimal form: one stays in the island and the newer one is a bubble at its right. Music does the same to Carrier.
- The minimal form is all that is left, so without the mark nothing says whose it is. The mark and a `!` fit in it; the mark and `3/5` do not, and `3/5` alone does.
- Only the case where Carrier's was there first was tried.

### 6. Clicks, and opening by itself

- A click on the closed activity opens it, and a button in it opens its address in the app, with the app behind and no window. The address of the activity itself (`widgetURL`) also arrived.
- An update with an alert opens the activity by itself for a few seconds, then it closes.
  Carrier does not use it: the person chose so on 2027-01-01, for its sound and for shared screens.

## The open view: the baseline

The person chose this one on 2027-01-01, after three tries on their Mac.

![An epic being built](mac-live-activity-spike/open-build.png)

![An epic that needs the person](mac-live-activity-spike/open-needs-you.png)

The values are the ones given to SwiftUI; on screen they come out about a tenth smaller.

- **First row**, in the leading and trailing regions, at the sides of the camera: the mark and the repository at 14 points, grey, and the step at 14, semibold, in its colour. 20 points of padding at the outer side and 3 above, over the margin of the system.
- **The rest**, in the bottom region, with 20 points of padding at the sides and 14 below: the title at 18, semibold; 3 points under it the line at 15, grey; 14 points under that the button or the bar.
- **Button**: a capsule as wide as the text area and 36 high, in the colour of the state, with black text at 16, semibold.
- **Bar**: 8 high, 5 between steps, 20 wide each step but the current one, which takes the rest and is cut in its slices, 2 apart: full for the done ones, at 55% for the others.
  Done steps green, the ones to come white at 38%.
  The mockup had them at 35% and 25%, about 2:1 over black; the person raised them to the 3:1 that a graphic needs to be seen.

On screen the content is then about 25 points from the sides and 15 to 20 from the bottom, clear of corners of about 45 points of radius.
The height was 137 points with the button and 115 with the bar, with a title of one line.
A title of two lines, a long repository name and the list of several epics were not tried.

## Also seen

- An app that quits without ending its activity, or is killed, leaves it in the island. The next launch finds it in `Activity.activities` and can end it.
- macOS kept drawing with the old extension after it was replaced, until its process ended and the version changed.
- An alert always sounds ([#2353](https://github.com/AshuLab/carrier/issues/2353)). `AlertSound` has only `.default` and `.named`, and the log of `MenuBarAgent` shows the default tone (Rebound) with every name tried: a silent WAV or CAF in the app's resources or the extension's, by name, by path, with no extension, an empty name and a sound of the system.
- Not tried: a Mac without a Dynamic Island, an Intel Mac, VoiceOver.
