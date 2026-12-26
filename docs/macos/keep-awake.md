# Keep awake

Keeps the Mac from sleeping on its own, by hand or while agents work.
It is in the menu bar's menu and on its own Settings page (`SettingsPage.keepAwake`, below the divider with no heading, after Dictation).
Why it was built and what was left out: the [spec](../specs/keep-awake.md).

## What the person sees

- **The menu bar item's menu** has a Sleep row, with the time left or the state at its right while the Mac is held, and a submenu:
  - The first item says what a click does, with the state under it.
    "Keep awake for 1 hour" starts the default length; with a keep awake by hand running it reads "Stop keeping awake".
    Under it: "Off", "Awake · 1 h 12 min left", "Awake until you turn it off", "Awake while agents work", "Awake · 4 min after agents finished", "Paused: battery at 18 %" or "Off · wakes up when agents work".
    Once a shortcut is registered, the item shows its keys beside the title, so the shortcut is learned where it is used (`awakeMenuKey`).
    Keys the system refused are not shown, and neither are keys with a name and no character, such as an arrow or F5.
  - A submenu of lengths (30 min, 1 hour, 2 hours, 5 hours, Until I turn it off), with the one that runs checked.
  - A way to the page, which is where the switch "While agents work" is.
- **The icon**: a small cup shows after the rest while the Mac is held, and goes when it is not.
  Its tooltip says "Keeping the Mac awake" and VoiceOver reads "Carrier, keeping the Mac awake", with whatever else the icon draws before it (`IconState.words`, tested in `IconStateTests`).
- **The page**: Now (the state in a sentence, and the menu's first item as a button, which starts the default length or stops what runs by hand: a switch would read off while the agents hold the Mac), When you turn it on (Duration, Shortcut), With agents (the switch and Stay awake after they finish: Right away, 5, 15 or 30 min) and While it is awake (Keep the screen on, On battery, and Tell me when it stops by itself), which hold however it got awake.
  Reset puts the page back.
  The button's result is read out by VoiceOver.
- **The shortcut** turns keep awake on or off from any app.
  There is none until it is recorded, so no installed app loses a combination.
  The recorder is Dictation's (`ShortcutRecorderRow`, in `GlobalDictationGroup.swift`), with Clear for a shortcut that may be none.
  Keys that Dictation has are refused there, and Dictation's recorder refuses these.
  While either recorder listens, both global shortcuts are let go, so pressing one records it.
  If the system refuses the keys (another app holds them), the row says so and nothing is shown as active; it tries again when the keys are recorded again or Carrier comes back to the front.

## The rules

- It holds when something asks for it and the battery does not forbid it.
  What asks: a keep awake by hand (a length, or no end), or, with "While agents work" on, an epic running or a chat session working.
  After the work stops it holds for the grace, counted from the last time work was seen.
  A keep awake by hand wins over the agents: it shows its own time.
- Nothing is on when Carrier opens: a keep awake by hand is not kept across a relaunch, so nobody spends the battery without knowing.
  The switch "While agents work" is kept, and is off by default.
- **Whose work.** Keep awake is the app's, per Mac: it holds this Mac, and only this Mac's own work should hold it.
  The epics are This Mac's engine's, and the chat sessions counted are This Mac's own, whichever host the app is looking at: a session working on another host never holds this Mac, and with a remote host selected This Mac's own working sessions still do.
  The sessions service holds no power assertion, so each server keeps itself awake on its own machine; the app only takes care of the Mac it runs on.
  When This Mac's sessions service does not answer its last rows count as zero (they are not work happening now); a change of another host, answering or not, is none of its business (`keepAwakeWorking(for:)`).
  The notifications and the Dock badge take the sessions of every host, since the app has no server in use ([notifications](settings-app.md#notifications)).
- **Battery**: on battery, Stop below 20 % (the default; 30, 10, never, or only while plugged in).
  Paused is not off: it goes on by itself when the Mac is plugged in or charged again.
  A Mac with no battery is never on battery.
- **The screen**: the Mac is held awake and the screen may sleep.
  "Keep the screen on" holds the display too.
- **What it does not stop**: closing the lid and Sleep in the Apple menu.
  An assertion cannot, and the page says so.
  The way that does (`pmset disablesleep`) needs an administrator password and leaves a setting of the whole system behind if the app dies; it is not used.
- **Notifications**, always shown as a banner even with Carrier in front (they are not subject to "only when away"):
  - when it stops by itself: a keep awake by hand that ran out, or the battery's pause (the Notifications page's quiet hours do not apply);
  - when a keep awake is asked for and cannot start because of the battery or the plug: "Keep awake is waiting", since the menu closed on nothing.
  - Not when the person stops it or changes a setting, nor when the agents' own keep awake ends after the grace: that is the ordinary end and says nothing.

## Code and tests

One power assertion for the system (`PreventUserIdleSystemSleep`) and one for the display (`PreventUserIdleDisplaySleep`), taken through `IOPMAssertionCreateWithName` in `Carrier/Platform/SystemKeepAwakeAssertion.swift`, behind the `KeepAwakeAssertion` that `Carrier/Platform/KeepAwakeController.swift` takes.
They are the system's own: they go when the app quits or dies, with no child process and no password.

- The decision, the time left and the words are pure functions in `CarrierCore/KeepAwake/KeepAwake.swift` (`awakeDecision`, `awakeStatus`, `awakeRemaining`, `awakeToggleTitle`, `nextAwakeChange`, `awakeMenuKey`, the notices), tested in `KeepAwakeTests`.
- The controller feeds them the epics running (from the engine's snapshot, in `AppDelegate.watchCarrier`), the chat sessions working (This Mac's host alone, decided by `keepAwakeWorking(for:)` in `CarrierCore/KeepAwake/KeepAwakeSessions.swift` and fed by `SessionsPipeline`, which `watchSessions` runs (`SessionsPipelineTests` check it with a fake sink, a remote host never reaching it); zero when This Mac's host does not answer: a stale update; `SessionsPipelineTests` and `KeepAwakeControllerTests` reach it), the battery (`KeepAwakeAssertion.watchPower`, `IOPSNotificationCreateRunLoopSource` in the adapter) and the settings, and a timer wakes it at the end of a length or of the grace.
  It is started on the shared instance only, and not under a self-test or a smoke run.
- `KeepAwakeControllerTests` give the controller a fake `KeepAwakeAssertion` and `GlobalShortcut`, a clock, a battery and a notification of their own; `SystemKeepAwakeAssertionTests` ask the system itself (`IOPMCopyAssertionsByProcess`) what the process holds, so an assertion never let go is seen.
  Their fake shortcut refuses the same keys twice, as the system does.
- The controller is `KeepAwakeController.shared` (`KeepAwakeController+App.swift`), and `GlobalDictationController.shared` is built the same way.
- Untested: what the items of the status menu do (`KeepAwakeMenu.swift`; `AppShellSpanishTests` checks their words), the page (`KeepAwakeTab.swift`), the cup of `IconController`, and how `AppDelegate` reads the epics and the sessions.
