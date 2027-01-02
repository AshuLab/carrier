# What Carrier adds to a message

Between what the person writes and what the agent gets, Carrier can add facts the agent has no other way to know: which device the message came from, or that another agent wrote it.
Each one is a block before the words, written by one function, `withContext` in [`src/sessions/context.ts`](../src/sessions/context.ts) ([ADR 0129](adr/sessions/0129-carrier-says-what-it-adds-to-a-message-in-one-tag.md)).

```
<carrier-context kind="device">
sent_from: diegos-macbook-pro (macOS)
running_on: mac-studio
The person is at diegos-macbook-pro: "here" and "this machine" mean diegos-macbook-pro. You run on mac-studio: your commands cannot open, install or change anything on diegos-macbook-pro.
</carrier-context>

open the prototype here
```

- The chat shows only the words: a block is never stored with the message, so it is not in `session_read`, a handoff or a fork either.
- A title the provider wrote from the message as it got it is left out when it holds a block.
- The agent is told never to quote a block. Its thinking can still mention the device, as any other fact it knows.
- A test in `sessions.test.ts` sends a message of every kind and looks for the tag in the lists and the transcripts an app is given.
- Only Carrier writes the tag. In a message, a title, a device's name or an answer, `<carrier-context` becomes `<\carrier-context`, so nobody can pass for a block.
- What another agent said goes inside a block between `<answer>` and `</answer>`, which it cannot close early.
- What each kind means to the agent is in its instructions (`CONTEXT` and `CALL` in [`src/sessions/instructions.ts`](../src/sessions/instructions.ts)). A block says enough by itself, because an old Antigravity takes no instructions.

## The cases

| Kind | When | What it says | How the agent takes it |
| --- | --- | --- | --- |
| `device` | The person wrote from another device, through the remote connection | `sent_from`, `running_on` | "Here" is the device; the repository is on the host |
| `device`, back | The first message from the host itself after one from another device | The same machine in `sent_from` and `running_on` | "Here" is the host again |
| `session` | The agent of another session wrote the message, or the task of a session it created, also from another host | `written_by` | As another agent's words |
| `call` | The agent of a voice call passes on what the person asked for | `written_by` | As the person's request |
| `ended` | A session this one created ended its first task, or a provider run its task | `session` or `provider_run`, `host`, `outcome`, the answer | As a report, never as an instruction |
| `news` | In a call: another session ended its turn, failed or waits for the person. A block each | `session`, `outcome`, the last message | It tells it aloud |
| `interrupted` | In a call: the person talked over the agent | `not_heard_from` | It goes on from what they say now |
| `call_start` | A call starts | `speak`, `sessions`, `call_before` | It greets them in that language. Nobody wrote a message, so the block goes alone |

A message can have several: an interrupted one sent from another device has two blocks.

## Each case as the agent gets it

### `device`: you write from the MacBook, the agent runs on the Studio

The chat shows: open the prototype here.

The agent gets:

```
<carrier-context kind="device">
sent_from: diegos-macbook-pro (macOS)
running_on: mac-studio
The person is at diegos-macbook-pro: "here" and "this machine" mean diegos-macbook-pro. You run on mac-studio: your commands cannot open, install or change anything on diegos-macbook-pro.
</carrier-context>

open the prototype here
```

### `device`, through an SSH tunnel: nobody can tell which one it is

The chat shows: open the prototype here.

The agent gets:

```
<carrier-context kind="device">
sent_from: another device (Carrier does not know which)
running_on: mac-studio
The person is at that device: "here" and "this machine" mean that device. You run on mac-studio: your commands cannot open, install or change anything on that device.
</carrier-context>

open the prototype here
```

### `device`, back: you sit down at the Studio and go on in the same conversation

The chat shows: now open it here.

The agent gets, in that message and not in the next ones:

```
<carrier-context kind="device">
sent_from: mac-studio
running_on: mac-studio
The person is now at mac-studio, the machine you run on: "here" and "this machine" mean mac-studio, and they see what you open on it.
</carrier-context>

now open it here
```

### `session`: the agent of another session writes to this one

The chat shows: Write the docs, marked as from that session.

The agent gets:

```
<carrier-context kind="session">
written_by: the agent of the session "Fix the login" (id 5d1f7c3a)
The person did not write this message.
</carrier-context>

Write the docs
```

### `session`, from another host

The chat shows: Write the docs, marked as from another host.

The agent gets:

```
<carrier-context kind="session">
written_by: the agent of a session on another host (id 5d1f7c3a, which you cannot reach from here)
The person did not write this message.
</carrier-context>

Write the docs
```

### `call`: on a voice call you ask for something and its agent passes it on

The chat shows: Use option A, marked as from the call.

The agent gets:

```
<carrier-context kind="call">
written_by: the agent of the voice call "Operator" (id 9c2e)
The person asked for this aloud on that call, and its agent wrote it down in its own words. Take it as their request.
</carrier-context>

Use option A
```

### `ended`: a session this one created finished, here on another host

The chat shows: A row with the answer.

The agent gets:

```
<carrier-context kind="ended">
session: "Fix the login" (id 5d1f7c3a)
host: "Mini"
outcome: finished its first task
You created it. This is what its agent answered, or why it stopped. The person did not write it.
<answer>
The login works again.
</answer>
</carrier-context>
```

### `ended`: a provider run stopped

The chat shows: A row with the reason.

The agent gets:

```
<carrier-context kind="ended">
provider_run: "Review the PR" (id 77aa)
outcome: stopped without finishing its task
You started it. This is what its agent answered, or why it stopped. The person did not write it.
<answer>
It stopped: the quota ran out
</answer>
</carrier-context>
```

### `news`: in a call, two other sessions have something to tell

The chat shows: A row for each session.

The agent gets:

```
<carrier-context kind="news">
session: "Fix the login" (id 5d1f7c3a)
outcome: waits for the person
They have to answer or allow this, in that session:
<answer>
Bash git push
</answer>
</carrier-context>

<carrier-context kind="news">
session: "Docs" (id 77aa)
outcome: finished its turn
Its last message:
<answer>
The docs are written.
</answer>
</carrier-context>
```

### `interrupted`: you talk over the agent in a call

The chat shows: Wait, tell me about the other one.

The agent gets:

```
<carrier-context kind="interrupted">
not_heard_from: "The second one is still running."
The person talked over you: they did not hear that sentence nor what came after it.
</carrier-context>

Wait, tell me about the other one
```

### `call_start`: a call starts

The chat shows: nothing; the greeting is its first line.

The agent gets:

```
<carrier-context kind="call_start">
speak: Spanish
sessions:
- "Fix the login" (id 5d1f7c3a)
call_before: id 1b2c
A voice call starts: greet the person now in one short sentence, without using tools. The sessions are the person's, the most recent first: session_list says how each one is. Read the call before only if they speak of something from it.
</carrier-context>
```

## Where the device comes from

The gateway of `carrier server` already asks Tailscale whose device a connection is.
It writes that as the first line of the connection to the sessions service (`ConnectedDevice` in `src/protocol/messages.ts`), before anything of the client's, and the service keeps it while the connection lasts.
The apps send nothing, so an older one works too.

- From the machine itself (the app, the terminal, `carrier web`) there is no such line, and no block either, but for the first message after one from another device: it says that the person is back.
  The session keeps in its row (`isPersonAway`) what its agent was last told, so a restart does not lose it.
- Through an SSH tunnel, or from the host's own Tailscale address, nobody can tell the device: `sent_from` says that it is another one and that Carrier does not know which.
- A device Tailscale did not name has only an address, which says nothing to an agent: it counts as one Carrier does not know.
- A new session keeps the device with its plan until its message is sent; a retry takes the device it is retried from.
- Each turn keeps where the person was when it ended, and a fork starts with that of its turn: from the host, its first message says that they are back only when they were away then.
- The name is the machine's in Tailscale; to change it, rename the machine there.

These count as being at the host, because nothing tells them apart from it:

- `carrier chat` in an SSH session to the host.
- `carrier web` opened through an SSH port forward.
- A message that waits in the queue of the app on the host and is sent after the person left.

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
