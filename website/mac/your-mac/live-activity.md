# See your epics in a Live Activity

While [Fleet](/fleet/start/what-is-fleet) works on an epic on this Mac, its step stays in sight, whatever app you are in.
On a MacBook Pro with a Dynamic Island it is there.
On other Macs, macOS shows Live Activities in the menu bar, as Apple describes it.

## What you need

- macOS 27.3 or later.
  On an older macOS, Carrier works the same without it.
- A Carrier window on screen when it appears.
  It can be behind other windows, but not closed, minimized or hidden.
  If it is, the activity appears when a window is back on screen.

Once it is there, you can close the window.

It is only in the Mac app, and only for the epics of this Mac, not the ones of your other hosts.

## What it shows

Closed, it is Carrier's mark and one step: `Build 3/5`, `Review 2`, `Final`.
With several epics, their number goes beside the mark, and the step is the one of the epic that changed last.
One that needs you goes before the others, and then one that failed.

Besides the steps, you can see:

| You see | It means |
| --- | --- |
| **Needs you**, amber | An agent has a question, or there is something to decide |
| **Failed**, red | It stopped on an error |
| **Ready**, green | It waits for you to test it |
| A time, a date or **No quota**, grey | The account has no quota, or its provider had an error, and the epic goes on by itself |

## Open it

Click it to see the epic's title, what is being done, how far it is and the time in this step.
Several epics are a list, except when the first one has a button: then you see that one, and how many more there are.

When there is something to do, a button opens the epic in Carrier or its pull request in the browser.
You answer in Carrier, not from the activity.

The activity never opens by itself and makes no sound: when an epic needs you or fails, its word and its colour change.

## When you share your screen

Closed, it names no project and no epic.
Open, it shows the repository and the epic's title, or the agent's question, and it opens only when you click it.

## When it goes away

It leaves when no epic is under way, when you stop Fleet in the app and when you quit Carrier.
An epic that is ready stays five minutes, and one that needs you or failed stays an hour.
After that hour, the dot on the [menu bar icon](menu-bar-and-dock.md) still tells you.

macOS ends any Live Activity after eight hours, and Carrier's also goes if Fleet does not answer for a minute.
With epics still under way, it comes back as soon as a Carrier window is on screen.

If you dismiss it, it stays away until Fleet has no epic under way.

If it turns grey and says **No recent news**, Carrier stopped without closing it: open Carrier again.

## Turn it off

Turn off **Live Activity** in **Settings › Notifications**.
It goes away at once, and your notifications do not change.

If the switch is on and nothing appears, macOS may not allow Carrier's Live Activities.
That page then says so, with a button to System Settings.
