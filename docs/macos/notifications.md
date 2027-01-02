# Notifications

The map of what the Mac app tells the person, when, and which switch turns it off.
Every kind is on until the person turns it off (Settings › Notifications); what each one shows and how it is delivered is in [settings-app](settings-app.md#notifications).

## The rule

A notification is for something a person has to do, or has to know to do the next thing: an epic or a session waits for a decision, something is ready to try, something stopped or failed.
Each is told once, when it begins, and again only if the person chose to be reminded.
The [Fleet activity](fleet-activity.md) is not one: it shows a state and is none of the kinds below, though macOS opens it, with a tone of its own, for some of the same stops.

## How one is made

Four layers, each with one job (`CarrierCore/Notifications/`); the app wires them in `Carrier/Platform/AppNotifications.swift`.

```
engine states ──▶ EngineNotificationSource ─┐                         ┌─▶ SystemNotificationCentre (banners, click)
chat sessions ──▶ ChatNotificationSource ───┼─▶ NotificationHub ──────┤
any part of the app ── hub.post(...) ───────┘   policy · waiting      └─▶ Dock badge
```

| Layer | File | Job |
| --- | --- | --- |
| Model | `AppNotification.swift` | `AppNotification` and its `NotificationKind`: the one table that says a kind's switch, whether it reminds, shows in front and plays a sound |
| Source | `NotificationSource.swift`, `EngineNotificationSource.swift`, `ChatNotificationSource.swift`, `TerminalNotificationSource.swift` | watches a stream of states, compares the last with the new and answers with a `Reading`: what just happened (`events`, told once) and what waits now (`waiting`, for the badge and the reminders). The first input only seeds. Knows nothing of switches or delivery |
| Policy | `NotificationPolicy.swift` | what the person decided, read each time: which kinds are on, sound, quiet hours, badge, reminder interval |
| Hub | `NotificationHub.swift` | the one door: applies the policy, stamps sound and quiet hours, keeps what waits (Dock badge, reminders) and hands the rest to the `NotificationCentre` |
| Delivery | `Carrier/Platform/SystemNotificationCentre.swift` | shows them in the system's centre; a click opens the window on the epic or the session |

The hub lives as long as the app does, with the window closed too.
Three feeds reach it (`Carrier/App/AppDelegate.swift`): the engine's states (`AppNotifications.react(to:)`, `EngineLink.states()`) and the chat host's session list (`AppNotifications.react(toSessions:)`, `watchChatSessions`, read every 5 seconds, 10 in Low Power Mode) and the terminals (`CarrierTerminalStore.onNotice`, set in `TerminalHost`, which gets what a pane's session says of an OSC 9 or OSC 777; `AppNotifications.react(toTerminal:)`).

### Adding one

- **From any part of the app** (it knows when it happens, like Keep awake ending): add a `NotificationKind` case, its switch if the person may turn it off (`design/preferences.json`, the Settings row and the copy) and call `AppNotifications.hub.post(AppNotification(.kind, title:, body:))`. The hub applies the policy.
- **From a stream of states** (the way the epics and sessions are): write a `NotificationSource` whose `observe` returns a `Reading`, make one in `AppNotifications` and feed it with `hub.feed(source, input)` where the states arrive. Put what waits in `Reading.waiting` to count it in the badge and, for a kind that `reminds`, repeat it.
- Add the row to the table below.

## What is told

| Kind | Switch (`notify.*`) | When | Opens |
| --- | --- | --- | --- |
| An epic needs a person | `needsYou` | an epic becomes `needs_human`; one that waits for its quota does not count | the epic |
| An epic is ready for test | `readyForTest` | an epic enters the ready-for-test list | the epic |
| A problem | `problem` | the snapshot's `problem` text appears or changes; GitHub starts refusing a watched repo; Carrier stops and the app did not ask for it; a stop that waits for the agents is silent, whoever asked for it | the window |
| A session needs attention | `chatNeedsAttention` | a live session goes from working to waiting for an approval or an answer; or a session it started (a delegation) begins to wait | the session |
| A session failed | `chatFailed` | an idle session that did not have one now has a failure: the host could not prepare it, or its last turn ended in an error (`lastOutcome` of the host's list) | the session |
| A session is done | `chatDone` | a live session goes from working to idle with no failure | the session |
| A program in a terminal asks | `terminal` | a program in any pane (a terminal's, a session's or an epic's) writes OSC 9 or OSC 777: a finished build, a tool that waits for you | the pane |
| Keep awake ended | none | Keep awake stops by itself (battery, timer) | nothing |

The session of a voice call tells none of these and counts in no badge: the call says it aloud and on its own control ([calls](calls.md)).
The menu bar icon's dot does count it while it waits with no call to show it ([the dot](settings-app.md#the-menu-bar-icons-dot)).

A program's text is cleaned (one line, no control characters, 80 characters of title and 300 of body) and a pane that asks again within a second is told once.
The bell alone is not told: it is too common. It still rings and flashes as the terminal settings say.
An archived session, one the list did not have before and any other change of state say nothing.
A turn the person interrupts is not a failure.

## What the Dock shows

The badge (`notify.dockBadge`) is the count of what waits for a person now (the `weight` of every `WaitingItem` the sources report): the epics that need one, the epics ready for test, the live sessions waiting for an approval or an answer and the sessions they started that wait.
It follows the state, not the notifications, so it drops as soon as the person answers.
A session that failed is told but not counted: it stays failed until the person writes to it again, and one that is left alone would hold the number up for good.

## How they are delivered

- Only when Carrier is not in front (`notify.onlyWhenAway`): no banner while the app is the active one. The test and Keep awake's end always show.
- Sound (`notify.sound`), Quiet hours (`notify.quiet*`, a quiet one goes to the Notification Center with no banner or sound) and Remind me again (`notify.reminder`, every 15 minutes or an hour; never by default) apply to every kind; Ready for test and Done never remind.
- The permission is asked when the first notification is due; macOS's answer is on the [Permissions page](settings.md#permissions-page).
