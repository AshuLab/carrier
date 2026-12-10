# Notifications

The map of what the Mac app tells the person, when, and which switch turns it off.
Every kind is on until the person turns it off (Settings › Notifications); what each one shows and how it is delivered is in [settings-app](settings-app.md#notifications).

## The rule

A notification is for something a person has to do, or has to know to do the next thing: an epic or a session waits for a decision, something is ready to try, something stopped or failed.
Each is told once, when it begins, and again only if the person chose to be reminded.

## How one is made

`NotificationWatcher` (`CarrierCore/Settings/Notifications.swift`) compares the last state it saw with the new one and posts what changed; the first state after the app opens, or after Carrier was stopped, only seeds.
It lives as long as the app does, with the window closed too.
Two feeds reach it (`Carrier/App/AppDelegate.swift`): the engine's states (`react(to:)`, `EngineLink.states()`) and the chat host's session list (`react(toSessions:)`, `watchChatSessions`, read every 5 seconds, 10 in Low Power Mode).
`SystemNotificationCentre` (`Carrier/Platform/SystemNotificationCentre.swift`) shows them; a click opens the window on the epic or the session.

## What is told

| Kind | Switch (`notify.*`) | When | Opens |
| --- | --- | --- | --- |
| An epic needs a person | `needsYou` | an epic becomes `needs_human` | the epic |
| An epic is ready for test | `readyForTest` | an epic enters the ready-for-test list | the epic |
| A problem | `problem` | the snapshot's `problem` text appears or changes; GitHub starts refusing a watched repo; Carrier stops and the app did not ask for it | the window |
| A session needs attention | `chatNeedsAttention` | a live session goes from working to waiting for an approval or an answer; or a session it started (a delegation) begins to wait | the session |
| A session failed | `chatFailed` | an idle session that did not have one now has a failure: the host could not prepare it, or its last turn ended in an error (`lastOutcome` of the host's list) | the session |
| A session is done | `chatDone` | a live session goes from working to idle with no failure | the session |
| Keep awake ended | none | Keep awake stops by itself (battery, timer) | nothing |

An archived session, one the list did not have before and any other change of state say nothing.
A turn the person interrupts is not a failure.

## What the Dock shows

The badge (`notify.dockBadge`) is the count of what waits for a person now (`dockBadgeCount`): the epics that need one, the epics ready for test, the live sessions waiting for an approval or an answer and the sessions they started that wait.
It follows the state, not the notifications, so it drops as soon as the person answers.
A session that failed is told but not counted: it stays failed until the person writes to it again, and one that is left alone would hold the number up for good.

## How they are delivered

- Only when Carrier is not in front (`notify.onlyWhenAway`): no banner while the app is the active one. The test and Keep awake's end always show.
- Sound (`notify.sound`), Quiet hours (`notify.quiet*`, a quiet one goes to the Notification Center with no banner or sound) and Remind me again (`notify.reminder`, every 15 minutes or an hour; never by default) apply to every kind; Ready for test and Done never remind.
- The permission is asked when the first notification is due; macOS's answer is on the [Permissions page](settings.md#permissions-page).
