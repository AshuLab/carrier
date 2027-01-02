# The Fleet activity

The Live Activity of the Mac app: the step of this Mac's epics, in the Dynamic Island, or in the menu bar of a Mac without one, while Carrier is behind other windows.
It needs macOS 27.3 or later; before that the app is the same without it.
Only the native Mac app has it, and only for the Fleet of this Mac.
Why it is as it is: the [spec](../specs/fleet-live-activity.md); what was seen of macOS on a real Mac: the [research](../research/mac-live-activity-spike.md); how it is drawn: [ui](../ui.md#fleetactivityviews).

There is one activity for all the epics, and it only shows and opens: nothing is answered, resumed or cancelled from it.
The switch is Live Activity, in Settings › Notifications ([settings-app](settings-app.md#notifications)).

## What it shows

macOS draws it in three forms: closed, narrow (beside another app's activity) and open.
The words are the ones of the epic's [timeline](epics.md), in the app's language.

| Moment | Closed, beside the mark | Narrow | Open |
| --- | --- | --- | --- |
| Triage, Refine | the step | the mark and the step's symbol | what is being done |
| Build | the step, with the slices when there are ("Build 3/5") | the slices alone ("3/5"), or the mark and the symbol | the same |
| Review, a fix, the final review | the step, with the review's number ("Review 2") | the mark and the step's symbol | the same |
| An agent asks | Needs you, amber | the mark and a triangle | the question in the place of the title, and who asks it, if no other epic is behind |
| The reviewer and the builder disagree, or a quota stop that waits for the person's choice | Needs you, amber | the mark and a triangle | what happened |
| Stopped on an error | Failed, red | the mark and an octagon | the cause in a few words (`errorCause`): how to fix it is on the epic's page, where the button leads |
| Ready for test | Ready, green | the mark and a seal | the pull request that waits for the test |
| No quota, and it goes on by itself | the time it goes on, or its date when that is a day away or more, or "No quota" once that time has passed or while Fleet is paused; grey | the mark and an hourglass | no quota, and when it goes on |

A server error that goes on by itself is shown as the last one, but open it says only when it goes on.
In a row of the list, where a time alone does not say of what it is, the first says "No quota" and the second "Waiting".
On the screen, the closed and narrow forms name no project and no epic.
Open, one epic also has its repository and its title, or the question in the title's place; a list has the titles and no repository.
Each state has a symbol of its own, so the colour is never the only clue, whatever "Tell states apart by shape" says.
A retry that Fleet makes by itself is still the step it retries.

### The steps of an epic that runs

Open, one epic that runs has its steps in a bar under its words, with no names, since the first row says the one it is in:

- The done ones are green, the current one is wider and purple, and the ones to come are grey.
  In Build the current one is cut in its slices, the done ones full.
- They are the steps of the epic's timeline, as far as the engine's news say: Triage and Refine only while the epic is in them, each review it had, one more after a fix that answers changes while the limit allows it, the final review only with a lead reviewer, and Ready for test at the end.
- A single issue has no slices, and more slices than can be told apart are one piece, filled as far as they are done.
- With "Tell states apart by shape", or the system's "Differentiate without colour", the steps to come and the slices that are not done are outlines.
- The time in the step is at the end of the title's row, under the name of the step.
  macOS counts it from the moment the engine gives for the step, so the app sends nothing for it; a retry that begins the step again begins its time too.

An epic that has a button or waits for its quota, and a list, have no bar and no time.

### Several epics

First goes an epic that needs the person, then one that failed, then whichever changed last: its step, its round or its slices, or it stopped on its quota or became ready.
The one that goes first leads: the closed and narrow forms speak of it.

- Closed, the count is beside the mark, before the step of the one that leads ("3", "Review 2"); narrow, there is no count.
- The count is of every epic the activity could show: the ones that run, wait for their quota or are ready, and the ones that need the person or failed, each while it stays ([below](#when-it-comes-and-goes)).
- Open, they are a list in the same order: the count in the place of the repository, then a row for each with its title, cut when long, and its step, whole; three at most, and "… and 2 more".
- When the one that leads has a button, it is drawn as one epic is, and the others are only counted under its words ("… and 2 more").

The engine does not say which changed last, so the app compares each of its news with the one before; of the first news it is the epic that entered its step last.
Two that change in the same news go by the time the engine gives their step, and with the same time by their name, so the answer is steady.
A break with the engine changes nothing of this, and slices that an engine just started has not read yet are no change.

### The button and the click

An epic that needs the person, failed or is ready has a button under its words, in its colour:

| Moment | Button | Opens |
| --- | --- | --- |
| An agent or the triage asks | Answer in Carrier | the epic |
| Any other Needs you, and Failed | Open in Carrier | the epic |
| Ready for test | Open the pull request | the pull request, in the browser |
| Ready for test, with no pull request | Open in Carrier | the epic |

With the button the words take three lines at most, so the view stays under the 160 points that macOS gives.
A question takes two of them and who asks the third; any other title takes one, and what happened the rest.
With other epics behind, the last line says how many more there are, so who asks is not drawn.
A click on the closed activity only opens it.
Open, a click anywhere but the button opens the epic it shows, or Fleet's home when more than one epic is in it.
What opens in Carrier brings the window back when it is closed, minimized, hidden or on another page; the pull request opens only the browser.

### VoiceOver

In each form VoiceOver says the epic and its step and, of one that runs, how much is done ("One-step checkout, Review 1, 1 of 3 steps done"), also in the closed and narrow ones, where the screen names no epic.
Of an epic that asks those two say its title and its step, never the question, which only the open view says.
Of one that waits for its quota it says so and when it goes on, and it says the steps that the screen shortens whole ("Final review", "Ready for test").

## When it comes and goes

It starts with the first epic under way, is told of a change only when what it shows differs, and ends after the last.
While the engine answers, what has not changed is told again once two hours have passed, so macOS does not take it for old.
A queue with nothing running shows nothing.

**A window to start.**
macOS lets it start only while a window of Carrier is on screen, covered by others or not.
With the window closed or minimized, Carrier hidden or the screen locked, it starts when a window is next on screen; that is not an error and nothing is tried on a timer.
macOS learns of a window a moment after the app opens it, so each change of the windows is looked at twice, the second time a second later.
Once started it needs no window.

**How long each stays.**

- One that is ready leaves after five minutes.
- One that needs the person or failed leaves an hour after it stopped, also when it had stopped before the app opened.
- A quota stop that waited by itself and then needs the person is a stop of its own: its hour counts from the moment the app hears of that change, or from the first stop if the app was not open.
  The change counts once it has held for 45 seconds, and until then the epic is still shown as waiting: one resumed by hand loses its time at once too, and runs up to half a minute later.

None of this needs news from the engine or a window, and a time that passed while the Mac slept ends when it wakes.

**What ends it.**

- Quitting Carrier, turning the switch off, or stopping Fleet from the app, now or when its agents finish, ends it at once.
- When the engine falls silent for any other reason (a lost connection, `carrier restart`, an update of the app), it stays as it was for 60 seconds from the first silence, and ends only if no news came by then.
  An engine that is back with an epic under way goes on with the same activity, which matters with the window closed: macOS would refuse another.
  While a stop asked for in the app waits for an agent at work, a silence is a break like any other.
- One the person takes away stays away until the engine says that nothing is under way, also across a silence, or until the switch is turned off and on.
- One the system ends (Apple gives an activity eight hours) is replaced by the same rule as the first.
- One left by a Carrier that died is ended by the next launch, and macOS marks it old four hours after it was last told something.
  An old one is drawn grey, says "No recent news" in the place of what was being done or of how many more there are, has no running time, and VoiceOver says it too.
- When the person does not allow Carrier's activities in the system's settings, the log says it once and nothing is tried until macOS says that they do.
  With the switch on, Settings › Notifications says so above its groups, with a button to the page of System Settings that has them.

## It never opens by itself

Only a click opens it.
macOS can open an activity with an alert, and Carrier asks for none: each plays macOS's own tone, which cannot be silenced ([what was tried](../research/mac-live-activity-spike.md#also-seen)), and would show the epic or its question on a shared screen.
The word and its colour change when an epic comes to need the person or fails, and the [notification](notifications.md) is what calls.

## Its addresses

The button and the click open an address that the app answers to:

- `<scheme>://epic/<owner>/<repository>/<issue>`: that epic.
- `<scheme>://pull/<owner>/<repository>/<issue>`: the pull request of that epic, in the browser.
- `<scheme>://fleet`: Fleet's home.

The scheme is the app's bundle id (`dev.ashulab.carrier`, and `dev.ashulab.carrier.dev` for Carrier Dev), so one never opens the other's; the server code an iPhone scans is a `carrier:` link, which the Mac app does not take.
Any web page or app can open an address, so what comes in one is not trusted: it is read whole or not at all, and it can only choose what is on screen.
One that is malformed, or names an epic the app does not list, only opens the window.
The web address of a pull request is made of the repository and the number the engine said, never of the address, and is GitHub's.
An address that opens the app waits for the first news of the engine, which says which epics there are.
An address never starts Fleet: when one launches the app, a valid one or not, "Start Fleet when the app opens" does nothing in that launch, and the person can still start it by hand (`shouldStartOnOpen`).
The rest of what the app does when it opens goes on as in any launch, since the address has no say in it: it starts the sessions service, asks an agent nothing is kept of for its models, looks for updates and brings an older Homebrew `carrier` up to date.
Nothing remembers an address: each time one is opened, its page comes back to the front, also when the same one is repeated.

## Where it lives in the code

The app decides and the extension only draws.

- `CarrierCore/Fleet/`: `FleetActivity` says what shows from a snapshot, a time and what was heard before (`FleetActivityPast`); `FleetActivityKeeper` starts, updates and ends it over the port `CarrierCore/Platform/FleetActivitySystem.swift`; `FleetAddress` is the addresses and `fleetDestination` where each leads.
  Tests: `FleetActivityTests`, `FleetActivityKeeperTests` with a fake, `FleetAddressTests`, most of it what is refused.
- `CarrierUI/Epics/FleetActivityViews.swift`: the views, `FleetActivityViewsTests` their height.
- `Carrier/Platform/`: `SystemFleetActivity` is the port over ActivityKit, and `FleetActivityKeeper+App` follows the windows and the switch.
  `Carrier/App/`: `AppDelegate` feeds it the engine's states, and `FleetAddressOpener` goes where an address leads.
- `macos/Sources/FleetActivity`: the widget extension, which puts the views in place.
  `build-app.sh` puts it in the app and declares the scheme ([README](../../macos/README.md)); `check-app.sh` checks both.

## Testing it

`--fixture-live-activity` (with `--fixture`) starts a real activity over a made-up epic that goes through its steps and its stops, or over several with `--fixture-several-epics`; no other fixture starts one.
What macOS asks of the build and of the window is in the [README](../../macos/README.md#fixture-mode).
Over it, `open -g 'dev.ashulab.carrier.dev://epic/acme/tienda-web/128'` opens its epic as a click on the activity does; look first that Carrier Dev is running with `--fixture`, or macOS opens it on the real Carrier folder.
