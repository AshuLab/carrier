# Fleet on the iPhone

Fleet is a tab: the epics of every host the person added, in one list.
Why the app joins them and no host knows another: [ADR 0128](../adr/app/0128-the-app-joins-the-fleet-of-every-host-and-no-host-knows-another.md).

## Where it comes from

- `HostsFleet` (`CarrierCore/Fleet/HostsFleet.swift`) has one `HostFleet` for each host the app shows, started and stopped with the scene.
  Each listens to its host's `EngineLink`, which reads the engine when it says that something changed, and less while the Fleet tab is not on screen (`watch`).
  Back from the background, a host that says nothing in 5 seconds is shown as one that does not answer: what it said before is old, and nothing is offered on it.
  Its clock may not agree with the phone's, so what is compared with its times is told in its own (`HostFleet.now`).
- What each host last said is kept in `Application Support/Carrier/fleet/<host id>.json` (`SnapshotKeeper`, the Mac's own), with no agent's text in it, nor why an epic stopped when an agent or its tool said it.
  Removing the host deletes its file.
- A host with Fleet stopped and nothing kept is asked for its settings file until it answers: that says whether Fleet is set up there at all.

## The list

`FleetList` (`CarrierCore/Fleet/FleetList.swift`) is the whole list as plain values, and the screen (`ios/Carrier/Fleet/FleetScreen.swift`) only draws it.

- The sections are Your turn, Ready to test, Left halfway, Running, Queued and Finished, with the empty ones left out and Finished folded.
- An issue is one row whatever hosts know it: one past the queue wins over a queued one, one that is not cancelled over a cancelled one, and then the newest.
  Of two queued ones, the one of a host that would take it now, then of one that answers: what a host out of reach last said of its queue is old.
  An issue queued again after it ended is queued, and one cancelled because another host took it is in no section.
- A row names its host with two or more hosts, and never in the queue, which nobody has taken.
- A queued epic says that it starts when there is room only while its host takes epics: not stopped, paused, stopping or out of reach.
- The filter keeps one host's epics and the queue.
- The tab counts the epics that wait for the person on a host that answers and runs Fleet, whatever the filter keeps.

## What is wrong

- A host that does not answer keeps its epics, the ready and the finished ones too, dimmed, with the age of what is known and nothing to do on them; that it does not answer is the capsule's to say, as in every tab.
- A host with Fleet stopped has its epics in Left halfway, with the age of what is known.
- A notice, with the host's name, says that Fleet is stopped, paused (with Resume) or stopping there, that it has a problem or cannot read a repository (with the engine's reason), or that its Carrier is too old.
  An engine with no `claims` is said only while another host runs Fleet too, since it may take an epic the other has.
- Hosts still connecting are named in a quiet line while the others show.

A pull asks every host that runs Fleet to look at GitHub now, and a toast says that it did or why not.

## An epic's page

`EpicScreen` (`ios/Carrier/Fleet/EpicScreen.swift`) draws the Mac's own timeline, header and GitHub's side, which live in `CarrierUI/Epics`; what they say is decided in `CarrierCore/Epics`.

- A row opens it by host, repository and issue (`EpicRef`), and `FleetEpic.page` finds who has it now: its host while that one has it past the queue, else whoever took it.
  So an epic that another host takes from the queue goes on in the same page, with that host's name.
  One that no host has any more says so, with a button to its issue.
- With its host away the page shows what was kept, with nothing at work, and a notice says since when and that it may go on; with Fleet stopped there it is drawn as the Mac draws it, and the notice says to start it on that host.
- The page on screen is what is read of its host (`HostFleet.show`): the epic, its sessions, and the events of the session that is open.
  A page that leaves does not stop what the next one reads, and nothing is read in the background.
- A done review opens on what it asked for and how each thing was settled (`FindingsCardView`), under who worked in it.
- GitHub's side is a sheet behind the button of the bar.

An agent opens its session (`EpicAgentScreen`), read only: the runs of `AgentSession` oldest first, a running one from its end, which it follows unless the person scrolled up, and a slice opens the work of its subagent.
The whole transcript is read page by page from its start, so there is no older part to ask for.
What is not in memory of a host that does not answer, or has Fleet stopped, is said in one line.

## What a stopped epic asks

`FleetEpic.stop` says what the person can do about it, from what the engine of its host lists, and `EpicStopView` (`ios/Carrier/Fleet/EpicStopView.swift`) draws it under the step it stopped in.
There is nothing to do while that host does not answer or has Fleet stopped.

- A question or a disagreement has its options, the phone's message box and, under them, Resume without answering.
  Resume waits while something is written, since it would drop it.
- With no quota, the choices are to wait, when it is known until when, or to go on with another account of that host.
- Anything else is a card with why it stopped and Resume.
- Resume says what will happen in a sheet first, and for an epic that failed offers the other accounts of its host for the role that failed (`resumeAccounts`).

Every request goes to the engine of the epic's host (`HostFleet.resume`, `goOn` and `answer`), and a file to the `pending` folder of that host through its sessions service, as in a chat.
What is written is kept by `EpicAnswers` for that host, epic and stop, in the app's preferences: it goes when it is sent, when the epic goes on and when the host is removed.
An answer that did not arrive, or was refused, stays in the box with the reason.
When the reply was lost, the box waits until the host lists the answer, or for a minute, before it lets the person send it again; the app never does it by itself.

## The hosts

The server button of the bar opens the hosts with Fleet (`FleetHostsSheet`): how it goes on each one (`FleetHostRow`), Pause or Resume with no question, and Look for epics now, which asks them all and names the ones that did not answer.
A host with Fleet stopped, stopping or out of reach offers nothing; a request that fails says why and leaves the row as the host has it.
A host's page has a Fleet row with the same words, which opens the list with that host's epics.

## On a wide screen

On an iPad and an open iPhone Duo, Fleet in the sidebar's foot turns the sidebar into the same list (`FleetScreen` with `openBeside`), and again goes back to the sessions with the conversation as it was.

- The epic opens beside the list, in the place of the one before, and its row is marked (`HostsFleet.viewing`, which the page on screen sets).
- The list and its filter are the shell's, and the epic's stack is the one of the Fleet tab, so folding, turning or resizing keeps both.
- Where the sidebar covers the rest (under 750 pt) it stays while it turns into Fleet's list and back, and leaves when an epic is chosen.
- GitHub's side is a column of the page from 820 pt of its width, and the sheet under that.
