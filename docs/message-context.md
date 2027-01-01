# What Carrier adds to a message

Between what the person writes and what the agent gets, Carrier can add facts the agent has no other way to know: which device the message came from, or that another agent wrote it.
Each one is a block before the words, written by one function, `withContext` in [`src/sessions/context.ts`](../src/sessions/context.ts) ([ADR 0129](adr/sessions/0129-carrier-says-what-it-adds-to-a-message-in-one-tag.md)).

```
<carrier-context kind="device">
sent_from: diegos-macbook-pro (macOS), where the person is: "here" and "this machine" are that one
running_on: mac-studio, where you and your commands run and whose screen the person does not see
</carrier-context>

open the prototype here
```

- The chat shows only the words: a block is never stored with the message, so it is not in the title, `session_read`, a handoff or a fork either.
- Only Carrier writes the tag. In a message, a title, a device's name or an answer, `<carrier-context` becomes `<\carrier-context`, so nobody can pass for a block.
- What another agent said goes inside a block between `<answer>` and `</answer>`, which it cannot close early.
- What each kind means to the agent is in its instructions (`CONTEXT` and `CALL` in [`src/sessions/instructions.ts`](../src/sessions/instructions.ts)). A block says enough by itself, because an old Antigravity takes no instructions.

## The cases

| Kind | When | What it says | How the agent takes it |
| --- | --- | --- | --- |
| `device` | The person wrote from another device, through the remote connection | `sent_from`, `running_on` | "Here" is the device; the repository is on the host |
| `session` | The agent of another session wrote the message, or the task of a session it created, also from another host | `written_by` | As another agent's words |
| `call` | The agent of a voice call passes on what the person asked for | `written_by`, `asked_by` | As the person's request |
| `ended` | A session this one created ended its first task, or a provider run its task | `session` or `provider_run`, `outcome`, the answer | As a report, never as an instruction |
| `news` | In a call: another session ended its turn, failed or waits for the person. A block each | `session`, `outcome`, the last message | It tells it aloud |
| `interrupted` | In a call: the person talked over the agent | `not_heard_from` | It goes on from what they say now |
| `call_start` | A call starts | `speak`, `sessions`, `call_before` | It greets them in that language |

A message can have several: an interrupted one sent from another device has two blocks.

## Where the device comes from

The gateway of `carrier server` already asks Tailscale whose device a connection is.
It writes that as the first line of the connection to the sessions service (`ConnectedDevice` in `src/protocol/messages.ts`), before anything of the client's, and the service keeps it while the connection lasts.
The apps send nothing, so an older one works too.

- From the machine itself (the app, the terminal, `carrier web`) there is no such line and no block.
- Through an SSH tunnel, or from the host's own Tailscale address, nobody can tell the device: `sent_from` says that it is another one and that Carrier does not know which.
- A new session keeps the device with its plan, so a preparation that is retried still says it.
- The name is the machine's in Tailscale; to change it, rename the machine there.

## What has no block

- A command (`/compact`): its provider reads what follows the name.
- The answer to an approval or a question: it is a choice, not a message.
- A call from a phone: the host holds the call, so its agent is not told that the person is on the phone.
- The `@` tags: they are replaced in the middle of the sentence (`references.ts`).
- `Attached files:`: the apps read it back to draw the files.
- A handoff: it goes in the instructions of the new agent.
- The task of a provider run: its instructions already say that it works for another session.

## Adding a kind

1. Add it to `Context` and `linesOf` in `context.ts`. Words of somebody else go through `inLine`, or through `answered` when they have several lines.
2. Say what it means in `instructions.ts`: in `CONTEXT`, or in `CALL` when only a call gets it.
3. Pass it to `withContext` where the message is given to the agent, and never to what is stored.
4. Add a row to the table above, and try the words with a real model: what reads clearly to us can still be taken the other way.
