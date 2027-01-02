# See your epics in a Live Activity

While [Fleet](/fleet/start/what-is-fleet) works on an epic on this Mac, its step stays in sight, whatever app you are in.
On a MacBook Pro with a Dynamic Island it is there; on any other Mac it is in the menu bar.

## What you need

- macOS 27.3 or later. On an older macOS, Carrier works the same without it.
- A Carrier window on screen when it appears. It can be behind other windows, but not closed, minimized or hidden. If it is, the activity appears when a window is back on screen.

Once it is there, you can close the window.

It is only in the Mac app, and only for the epics of this Mac, not the ones of your other hosts.

## What it shows

Closed, it is Carrier's mark and one step: `Build 3/5`, `Review 2`, `Final`.
It names no project and no epic, so you can share your screen.
With several epics, their number goes beside the mark, and the step is the one of the epic that changed last.

An epic that wants something of you goes before the others:

| You see | It means |
| --- | --- |
| **Needs you**, amber | An agent has a question, or there is something to decide |
| **Failed**, red | It stopped on an error |
| **Ready**, green | It waits for you to test it |
| A time, grey | The account has no quota, and the epic goes on by itself then |

## Open it

Click it to see the epic's title, what is being done, how far it is and the time in this step.
Several epics are a list.

When there is something to do, a button opens the epic in Carrier or its pull request in the browser.
You answer in Carrier, not from the activity.

When an epic needs you or fails, the activity opens by itself for a few seconds, and macOS plays a sound.

## When it goes away

It leaves when no epic is under way, when you stop Fleet in the app and when you quit Carrier.
An epic that is ready stays five minutes, and one that needs you or failed stays an hour.
After that hour, the dot on the [menu bar icon](menu-bar-and-dock.md) still tells you.

If you dismiss it, it stays away until Fleet has no epic under way.

## Turn it off

Turn off **Live Activity** in **Settings › Notifications**.
It goes away at once, and your notifications do not change.
