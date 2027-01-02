# Fleet shows as a Live Activity on the Mac

Status: implemented (unreleased)

Source: AshuLab/carrier#2348

## Problem

A person with epics running on their Mac cannot see how they are going without opening Carrier.
An epic takes from minutes to hours and goes through triage, build, reviews and fixes while the person works in another app.
The menu bar icon says how many run and that one stopped, but not which step any of them is in; a notification says that something ended or needs them, once, and goes.

What is missing is visibility, not another alert: the person wants to glance and know where their epics are.
It is solved when, with Carrier behind other windows, they can say which step their epics are in without opening it.

This comes from the person who asked for it, on a MacBook Pro with a Dynamic Island; nobody else was asked.

## Solution

One Live Activity of the native Mac app and of no other, the Fleet activity ([glossary](../glossary/app.md)), that exists only while an epic of this Mac's Fleet is under way.
macOS 27.3 lets a Mac app start its own, and the system draws it in the Dynamic Island of the MacBook Pro that has one and in the menu bar of the other Macs: one design for both, drawn for the smaller room.
The engine, the sessions service and the protocol do not change: the app already hears this Mac's engine (`EngineLink`) and hands the activity what it shows.

**Closed**, the Carrier mark is on one side of the camera and the step, in a word, on the other.
With several epics the count goes beside the mark and the step is the one of the epic that changed last ("3 · Review 2"), so each advance is seen as it happens.
When another app has an activity too, macOS leaves each its narrow form, in the island or in a bubble beside it.
Carrier's is then the mark with the symbol, or the slices alone ("3/5"), which do not fit beside the mark.
Closed it names no project and no epic, so it is safe on a shared screen.
That holds only while it is closed: open, by a click, it shows the repository and the title or the question.
VoiceOver does say the title of the epic there, since a step alone does not say whose it is.

| Moment | Closed | Narrow or bubble | Open |
| --- | --- | --- | --- |
| Triage | Triage | symbol | Deciding whether it can be done without you |
| Refine | Refine | symbol | Settling what changes and what does not |
| Build, with slices | Build 3/5 | 3/5 | Building the epic: 3 of 5 slices done |
| Build, a single issue | Build | symbol | Making the change |
| Review | Review 1 | symbol | Looking at the pull request |
| Fixes | Fixing | symbol | Fixing the 2 changes |
| The pass after an approval with suggestions | Fixing | symbol | Working on the suggestions (the timeline says how many; the snapshot has no count of them, so here there is no number) |
| The next review | Review 2 | symbol | Checking the 2 fixes |
| Final review | Final | symbol | Looking at the whole pull request |
| Ready for test | Ready, green | symbol | It is ready, and a button that opens the pull request |
| An agent asks | Needs you, amber | symbol | The question, and a button that opens the epic |
| Reviewer and builder disagree | Needs you, amber | symbol | What happened, and a button that opens the epic |
| Stopped on an error | Failed, red | symbol | Why, and a button that opens the epic |
| No quota, goes on by itself | The time it goes on, grey | symbol | No quota, and when it goes on |

**Open**, one epic shows its title, its line and its steps, with the current one wider and the slices inside Build; a step that is not known for the epic is not drawn.
The time in the step is at the end of the title's row, counted by macOS.
How it is laid out was settled by the person on their Mac ([the baseline](../research/mac-live-activity-spike.md#the-open-view-the-baseline)): large text, few words, and everything well inside the round corners.
The step is named once, in the first row; the bar below has no names.
Several show as a list, each with its step: at most three rows, in the order below, and "… and 2 more".
Its first row says how many there are.
When the first epic has a button, it is drawn as one epic is, with its repository, its words and its button, and the others are only counted under its words: the rows do not fit beside the button in 160 points.
When there is something to do, its button takes the place of the steps, which keeps every view under the 160 points Apple gives the expanded one on the iPhone.
The words are the ones the epic timeline already uses, in Carrier's language.

**What comes first**: an epic that needs the person, then one that failed, then whichever changed last.
Needs you and Failed therefore take the closed view from the running ones.
The activity never opens by itself, also when an epic comes to need the person or fails: its word and its colour change, and the notification is what calls.
A quota stop that waits for the person's choice is Needs you; only one that goes on by itself is grey.

**When it comes and goes**: it starts with the first epic under way and ends after the last; Fleet on with nothing running, or only a queue, shows nothing.
Ready stays five minutes.
Needs you and Failed leave an hour after the stop: the icon's dot and the notifications, which do not change, keep saying it.
A quota stop that waited and then needs the person's choice counts its hour from that change, which is believed after 45 seconds: an epic resumed by hand looks the same until it runs.
macOS lets it start only while a window of Carrier is on screen, covered by others or not.
With the window closed or minimized, or Carrier hidden, it starts when the window is next on screen, if an epic is still under way; the icon and the notifications cover the time between.
Once started, closing the window changes nothing; quitting Carrier, or stopping Fleet from it, ends it at once.
When the engine stops answering for any other reason (a lost connection, a restart, an update), the activity stays as it was for 60 seconds and ends only if no news came by then: macOS would not let another start with the window closed.
One the person dismissed stays away until the engine says that nothing is under way; a break in the connection does not bring it back.

**What it lets do**: its buttons open the epic in Carrier or the pull request, and nothing else.
A switch in Settings › Notifications turns it off, and it is on by default.
On a macOS older than 27.3 nothing changes, and the switch is not shown.

## Scope

1. As the builder of this, I know whether the idea holds before anything else is built: a throwaway build of Carrier Dev starts, updates and ends an activity with made-up data - done when the six open questions have a written answer in `docs/research/`, seen on a Mac with a Dynamic Island, and a person has read it and said to go on - no tests: it is thrown away.
2. As a developer, I build Carrier with its widget extension inside, signed inside out, and a release does the same for Apple Silicon and Intel - done when `build-app.sh` makes an app whose `.appex` passes `codesign --verify --deep --strict`, `sign-app.sh` signs it in order and still refuses a bundle it does not know, and the app opens on macOS 26 - seam: `macos/scripts/check-app.sh` over the built bundle.
3. As a person with one epic running, I see its step in a word while I work in another app, and it changes when the epic does - done when each row of the table gives its closed text, narrow text, symbol and colour from a snapshot - seam: the new pure rule in `CarrierCore/Fleet` (`PanelSnapshot` and a time in, what the activity shows out).
4. As a person with several epics running, I see how many there are and the step of the one that changed last - done when two snapshots in a row put first the epic whose step, round or slices changed, and a first snapshot takes the latest `stageSince` - seam: the same rule.
5. As a person, an epic that needs me or failed goes before the ones that run, and leaves an hour after it stopped - done when the order and the hour hold with the time given by the test, also for an epic that had stopped before the app opened - seam: the same rule.
6. As a person, I open the activity and read where the epic is and what it does, or each epic in a list - done when the open content of each row, its steps and the "more" line come out of the rule, in English and Spanish, and the views fit in 160 points - seam: the same rule for the words; the size in `CarrierUITests`, over the view.
7. As a person, a button of the activity opens the epic in Carrier, with the window closed or behind, or the pull request in the browser - done when the address of each button opens its epic, and one that names no known epic, or is malformed, only opens the window - seam: the pure parsing of the address in `CarrierCore`; the click itself is checked by hand.
8. As a person, the activity exists only while there is something to show - done when a fake activity hears one start at the first epic, updates only when what it shows changed, and one end after the last, at a quit, when Fleet stops, and for one left by a Carrier that died - seam: a port for the system's activity in `CarrierCore/Platform`, with a fake.
9. As a person, I turn it off in Settings › Notifications, or for Carrier in the system's own settings - done when the switch ends the activity at once, turning it on shows the epics under way, a refusal of the system is logged once and retried only when the system says it is allowed, and the row is missing before macOS 27.3 - seam: the same port and the page's rule (`NotificationsPage`).
10. As a person, I read what it is and how to turn it off - done when `docs/macos/` has its page, `docs/ui.md` its pieces, the changelog its line and the public site its mention - no tests: words.

## Decisions

- **The first story was a gate**, passed on 2027-01-01 ([what it found](../research/mac-live-activity-spike.md)): the person accepted that the activity cannot start with the window closed, and said to go on.
- **What shows is a pure rule**, as the timeline and the notifications are: a snapshot, the one before and a time go in, and a small value comes out. The extension draws that value and decides nothing. The value is plain and `Codable`, under the 4 KB Apple allows, so a long title or question is cut before it is sent.
- **Only the snapshot is read.** The `sessions` and `epic` replies are read only for the epic on screen, and a second reader would cost battery. So Triage and Refine are drawn only while the epic is in them, and Final only when `agents.lead` or `lead` says there is one.
- **"Changed last" is kept by the app**, comparing each snapshot with the one before: step, round, slices, stop. The engine has no such field and gets none.
- **An update is sent only when the value differs, or to renew it.** The time in a step is a date the system counts from, never a number sent each second.
  While the engine answers, a value that did not change is sent again every two hours, so an epic that stays long in a step is not marked stale.
- **Quitting and dying.** A quit ends the activity; each update carries a date after which the system marks it stale, and the next launch ends whatever an earlier run left.
- **Eight hours.** Apple documents that as the longest life of one activity, and the spike did not wait for it. When the system ends one and an epic is still under way, Carrier starts another by the same rule as the first: at once with a window on screen, or when there is one.
- **A start refused for lack of a window is not an error.** It is not logged as one nor retried on a timer: the window coming on screen is what tries again.
- **The address of a button is validated as input from outside**: any app can open it. It can only select an epic that the app already lists.
- **The toolchain.** The `macos-26` runners stop at the macOS 26.5 SDK, which has no ActivityKit for the Mac. The jobs that build the app go to GitHub's `xcode-27` runner with Xcode 27.3 chosen by name, since its default is 27.1. The app's own minimum stays macOS 26, with the new code behind an availability check.
- **How the extension is built**: without an Xcode project, its executable put in an `.appex` by `build-app.sh`. The spike did it with the compiler alone.
- **The extension has the sandbox, the app does not.** Without `com.apple.security.app-sandbox` the activity starts and is drawn empty, with no error, so the check of the built app looks for it. Its entitlements are a file of its own and `Carrier.entitlements` does not change.

**Lost**

- An activity for the chat sessions, the first idea: they start and end all day, have no progress to measure, and the one that waits already has its notification and the dot. Fleet has steps, a length and an end.
- An activity per epic: Carrier would fill the bar and compete with itself for the one place macOS gives.
- "3 epics" as the closed text with several running: the icon already counts them, and the steps would hardly ever be seen.
- Following one epic to its end: steadier, but the others advance unseen.
- Symbols alone: an eye with a 2 does not plainly say "second review".
- Answering a question from the island: the decision usually needs the context of the epic.
- The Fleet of other hosts: the Mac app has no page for their epics, so the activity would point at something it cannot open. The person decided that for now it belongs on the iPhone.
- A "numbers only" privacy option: closed it names nothing.
- Doing nothing, with the icon and the notifications as they are: neither says the step.
- The desktop (Electron) app too: it is possible in principle, with the same extension and a native bridge, but it would be its first native code, and both apps can be open at once over the same Fleet. The person chose the native app only.
- Opening by itself for some seconds when an epic needs the person or fails: it was built, and the person dropped it. macOS plays its own tone each time, with Carrier's sound off and in Quiet hours too, and it shows the question on a shared screen.
- Keeping Needs you until it is answered: an activity that stays all day is no longer looked at.

## Out of scope

- The Fleet of other hosts on the Mac, in the window or in the activity.
- Any other device: this is a feature of the native Mac app only. The iPhone, the iPad, the web page and the desktop app get nothing of it, and nothing in them changes.
- Sessions, voice calls, usage and Keep awake.
- Answering, resuming or cancelling from the activity.
- Any change to the notifications, the Dock badge or the menu bar icon.

## Open questions

The spike answered others ([research](../research/mac-live-activity-spike.md)).

1. Does it work signed with the Developer ID, notarized and downloaded? It needs the release's certificate, so the first signed build answers it ([what to check](../releasing.md#5-the-first-real-release-what-only-a-real-tag-proves)).
2. What does the system do at eight hours? The rule above holds either way; it is looked at when an activity lives that long.
3. Does a window in another space, or under a full-screen app, count as on screen? It was not tried: the app looks again when the person changes space, so the worst case is that it starts later.
4. How does it look on a Mac without a Dynamic Island? Nobody has seen it there.

Built, and still to be seen in Carrier on a real Mac:

- the button, and the click on the open view
- the bar of steps and the running time
- the list of several epics
- the app opening on macOS 26
- VoiceOver, listened to
- the permission turned off in the system's settings
