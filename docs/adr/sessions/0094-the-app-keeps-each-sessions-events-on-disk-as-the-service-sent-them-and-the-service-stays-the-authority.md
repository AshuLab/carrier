# 0094 - The app keeps each session's events on disk as the service sent them, and the service stays the authority

- Status: proposed
- Date: 2026-12-14

## Context

Opening a session in the app reads its whole transcript again, from the first event, in pages of 200, one request after the other, and draws nothing until the last one arrives.
Nothing is kept between two openings: each selection builds a new conversation model.
A session of 2,500 events (the largest on the machine this was written on) is 13 requests; the people who use Carrier expect hundreds of sessions and much longer ones.

What makes a cache safe here is that a chat event never changes.
The service stores events in order with an id that only grows, the person can neither edit nor delete one, and the mark that says a turn can be forked is held back until it is final ([0076](../server/0076-the-sessions-service-pushes-change-notices-and-the-client-pulls-the-state.md) already makes the client pull what follows its cursor).
The only ways an event disappears are that its session is deleted, and the one case where a message another session sent could not be delivered and is taken out again.

What does change is how the events are drawn: the rows of the conversation depend on what is pending, whether the session is working and the text still being written, none of which is in the stored events.

## Decision

We keep, in the app, a session cache: for each session, one file of the chat events exactly as the service sent them, one line each, in a folder of the app's caches named after the service's database ([0095](0095-the-sessions-service-answers-any-stretch-of-a-transcript-and-says-which-database-it-is.md)).
A file holds one unbroken stretch of the transcript, from its first line's id to its last one's, and only grows at its ends: new events are appended, older ones are put in front by writing the file again beside itself and replacing it.
A last line that was not finished is dropped when the file is read.
A line is the decoded event written again, so the name of the cache folder carries a format number that changes with any change of what an event holds, and a test that lists the event's keys fails when they change without it; a version with another number starts from an empty cache.
The folder and the files are readable by their owner alone, because for a remote host they are content of another machine, and the folder of a host the person removes goes with it.
The Keeper writes a `host` file in each cache folder with the id of the host that filled it, which is how the folder of a removed host is found.
A cache is compared only with a list the host answered: a host that is off says nothing about its sessions.

A session is cached once the person opens it or the app follows it, and the file goes with the session: the app compares the cache with the list of sessions, archived ones included, when it starts and whenever the list changes, and deletes the file of one that is not there, whether the clock removed it or the person did.
The service stays the authority; the app never answers for it, and a cache that is lost or deleted is rebuilt from the service.

An app that asks for it (the iPhone, `HostConnections.keepLists`) also keeps, for each host, its last list of active sessions, its last archived one and its last offers, in `lists/<host id>/` of the same folder, each as the line the service sent.
They are what the app shows when it opens, marked as old, until the host answers, and for as long as it does not.
No format number: the line is read by the decoder that reads it from the wire, and one that does not read is nothing kept.
Kept rows delete nothing: only a list the host answered does.
The same owner-only permissions and exclusion from backups apply, the folder goes with a removed host or a changed address, and no reply holds a token.
The Mac does not ask for them: it opens next to its own service.
The iPhone follows no session in the background, but runs the same clean-up: at launch and at each list.
It also has a limit, 200 MB, since the device is the person's: over it, the transcripts used longest ago go first (a file's date moves when its session is opened or written), and the newest one stays, as it may be on screen.
The person can clear the whole cache in Settings › General.

What is drawn is never cached: the rows are made from the events each time, for the newest ones only.
There is no copy in memory beyond what the open conversation holds: reading the newest events of a file takes milliseconds.

## Alternatives considered

SQLite (the system's `libsqlite3`, GRDB or SwiftData).
A table can be read by range and deleted by session, but the app never asks the cache anything but "the newest N", "the ones before this id" and "all of this session", which a file answers; it would add a wrapper (or a package) for a store with no query of its own, and a model of migrations for something that can simply be thrown away.

Caching the rows.
They are the expensive part to make, but they depend on live state and on the app's own code, so each release or each change of a pending approval would make them wrong; the events are the part that does not change.

A cache in memory.
A conversation that is closed and opened again is a file read of a few hundred kilobytes; keeping decoded models alive costs memory for every session visited and answers nothing the disk does not.

Having the service send a snapshot or a summary of a transcript.
It would move work to the one synchronous process that serves every client and make the service answer for a second shape of the same data.

## Consequences

A session that was seen opens without waiting for the service, and one that was not, opens from its tail ([0095](0095-the-sessions-service-answers-any-stretch-of-a-transcript-and-says-which-database-it-is.md)); the cost of opening no longer grows with the length of the transcript.

The app writes to disk for every event of a session it follows, and the cache grows with use: on the Mac, with no limit of its own, it is as large as what was opened, and goes as sessions go.
If that proves too much there, a limit is a later decision.

The one event the service can take back (a message another session sent that could not be delivered) can be in a cache: the service must stop doing that, or say it did.

The mark that says a turn can be forked is kept as it was when the event was sent; it can be stale when a folder is cleaned up afterwards, and the service refuses a fork it cannot make, which the app already shows.

Cache and service must agree on which database they talk about; if they do not (a Carrier folder was erased), the cache is dropped.
