# Fleet on the iPhone

Fleet is a tab: the epics of every host the person added, in one list.
Why the app joins them and no host knows another: [ADR 0128](../adr/app/0128-the-app-joins-the-fleet-of-every-host-and-no-host-knows-another.md).

## Where it comes from

- `HostsFleet` (`CarrierCore/Fleet/HostsFleet.swift`) has one `HostFleet` for each host the app shows, started and stopped with the scene.
  Each listens to its host's `EngineLink`, which reads the engine when it says that something changed, and less while the Fleet tab is not on screen (`watch`).
- What each host last said is kept in `Application Support/Carrier/fleet/<host id>.json` (`SnapshotKeeper`, the Mac's own), with no agent's text in it.
  Removing the host deletes its file.
- A host with Fleet stopped and nothing kept is asked for its settings file once: that says whether Fleet is set up there at all.

## The list

`FleetList` (`CarrierCore/Fleet/FleetList.swift`) is the whole list as plain values, and the screen (`ios/Carrier/Fleet/FleetScreen.swift`) only draws it.

- The sections are Your turn, Ready to test, Left halfway, Running, Queued and Finished, with the empty ones left out and Finished folded.
- An issue is one row whatever hosts know it: one past the queue wins over a queued one, one that is not cancelled over a cancelled one, and then the newest.
  An issue queued again after it ended is queued, and one cancelled because another host took it is in no section.
- A row names its host with two or more hosts, and never in the queue, which nobody has taken.
- The filter keeps one host's epics and the queue.
- The tab counts the epics that wait for the person on a host that answers and runs Fleet, whatever the filter keeps.

## What is wrong

- A host that does not answer keeps its epics, dimmed, with the age of what is known and nothing to do on them; that it does not answer is the capsule's to say, as in every tab.
- A host with Fleet stopped has its epics in Left halfway.
- A notice, with the host's name, says that Fleet is stopped, paused (with Resume) or stopping there, that it has a problem or cannot read a repository (with the engine's reason), or that its Carrier is too old.
  An engine with no `claims` is said only while another host runs Fleet too, since it may take an epic the other has.
- Hosts still connecting are named in a quiet line while the others show.

A pull asks every host that runs Fleet to look at GitHub now.
