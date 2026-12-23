# iPhone connection notices and empty states

Status: implemented

## Problem

The iPhone app says "the server does not answer" in many ways: a row or a large card in Sessions, a notice over the message box, a second one on a failed send that blames the agent, a modal alert on a swipe, and a line in Projects and New session.
It says it at the first failed read, so coming back to the app can show a notice that goes away by itself.
A state that fixes itself and one the person has to act on look the same.
The empty states use the Mac's sizes and carry little weight on a phone.

## Solution

One notice per screen, drawn by one component, and only where it applies.

| What happens | How the person is told |
|---|---|
| A server does not answer | a status capsule, grey |
| The person has to act (token, update, blocked) | the same capsule, orange |
| Something the person did failed | a toast, never a modal alert |
| There is nothing to show | a large empty state |

**The status capsule** is the look and animation of the chat's "Catching up", with content that changes: reconnecting, offline and since when, a server that needs a token or an update, several servers at once, Tailscale off on this iPhone.
There is never more than one: with several problems it says how many servers need attention, and what needs the person wins the colour.
A tap opens a bottom sheet with the way out, reusing `EmptyStateView`, `TokenCard` and `VersionNeededCard`; with several servers the sheet lists them first.
"Tailscale is off" is said only when no server answers and `Tailscale.isOn()` is false, since that check is a guess.

**Time.**
For the first 4 seconds of a server not answering nothing is said, then "Reconnecting…", and after 15 seconds "Offline".
Both are starting values, to be tuned on a real iPhone.
When the server answers again the capsule goes, with no message.

**Where it shows.**
Sessions and Projects say it for any server that is shown.
A chat, a new session's empty one too, says it only for its own server.
Remote Hosts says it in each row and shows no capsule; its tab carries "!" only for a server that needs the person.

**What needs the server is off while it does not answer**: send, Allow and Deny, Stop, the queued message, the agent change and New session's start.
Nothing is queued to be sent later, and what the person wrote stays in the box.

**Empty states** take the screen only when there is nothing to show: no server answers and nothing is kept, or there is truly nothing.
On the iPhone they are large: a bigger tile, a 24 pt title, a 16 pt line and a full-width button.
A screen that has data keeps it and shows the capsule instead.

Notices that are not about the connection (the agent is not signed in, the folder was deleted, the session is archived, asleep or deleted) do not change.
The Mac app does not change.

## Scope

1. Large empty states on the iPhone - done when every empty state that is a screen's content draws large on the iPhone and the Mac's draw as before - no tests: a view, checked in the simulator.
2. The status capsule and what it says - done when one component in `CarrierUI` draws it and one rule in `CarrierCore` decides what a screen shows from its servers' states and the time, with the priority and the 4 and 15 seconds above - seam: that rule in `CarrierCoreTests`.
3. The capsule and its sheet in Sessions, Projects, New session and the chat - done when `HostProblemRow`, the card over the rows, the chat's "Couldn't read this session" and the lines of New session are gone and each screen shows at most one capsule - no tests: views over the rule of 2, checked in fixture mode.
4. Actions off while a server does not answer, and the toast - done when the actions above are off, a swipe that cannot be done says so in a toast and no connection failure opens an alert - seam: `ConversationModel` and `SessionsList` in `CarrierCoreTests`.
5. Words and docs - done when the new words are in `design/copy` in English and Spanish, `docs/ios/` says how it behaves and the CHANGELOG has its line - seam: `pnpm design:check`.

Story 3 was built over the rows kept in memory; the offline session list, built apart, only changes what is kept at launch.

## Out of scope

- A queue of messages written offline.
- Fetching sessions that were never opened.
- Notifications.
