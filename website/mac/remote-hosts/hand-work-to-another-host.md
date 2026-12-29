# Hand work to another host

An agent can start a session on another of your hosts: to free this Mac, to use an account only that machine has, or to go on with the laptop closed.
It can use only a host you allowed. You allow one by naming it with `@` in your message.

## See and remove who may use a host

Open **Settings › Remote Hosts** and click the host.
**Hosts whose agents may use it** lists each one you allowed, This Mac included.
Press **Remove** beside one, and its agents can no longer use the host.
A host that does not answer is named under the list, because Carrier could not ask it.

Removing a remote host also takes the permission to use it from your other hosts.
It is removed at once; any host that did not answer is named, and keeps what you allowed it.
To take that back, add the removed host again once the other one answers, and remove the permission.

## Hand it over

Ask for it in your message: "run the tests on `@linux-box` while you keep going here, and fix what only fails there".

## What the agent checks first

Before it starts, the agent looks at whether the host answers and runs a version that fits, and whether it has the account, the model and the project you asked for.
When something is missing, it says what that host has instead and waits for you. It does not pick another host or account on its own.

## Where the session works

The new session is in that host's list, and you open it there.
The project must be one registered on that host.
When you name none, it is the one there with the same GitHub repository as the session that asks, written as https or ssh; a fork is another repository.
When none or several have it, or the session that asks has no GitHub repository, such as a scratch session, nothing is created and the agent asks you which project.
In a git repository the session works in a new worktree cut from the default branch, never in the project's own folder.

## Its permissions

It starts with the permissions, model and reasoning that host has for new sessions of that account, as if you had started it there.
The permissions of the session that asked do not travel with it, so check what each host is set to.
A host where you set nothing starts it with Free: the agent works there without asking.

## What is not pushed

The other machine has only what was pushed.
When the task is about work that is not pushed, the agent says so and asks before it pushes, and the task it sends names the branch or pull request.

## What comes back

When the new session finishes its first task, well or not, the session that asked gets its answer and goes on from there, once, as for a session on the same host.
You do not ask for it, and the agent does not keep checking.
When the new session waits for your approval, the one that asked shows that it needs you; you answer on the host where it runs.
The session that asked cannot read, write to or stop the new one: open it on its host to go on with it.

This also works with the app closed: the machine of the session that asked is the one that waits.

## When a host is down

An answer is not lost if either machine is asleep or out of reach for a while, or if Carrier restarts on the one that asked.
The one that asked keeps trying, and gets the answer when it can reach the other again.

It is different when the new session is cut before it finishes its first task: its machine is shut down, Carrier stops or restarts there, or you close the session.
The task does not go on by itself.
The one that asked is told it was not finished, once that machine can be reached again.
The session is still there: open it on its host to go on with it.
If the other host's token was renewed, name it with `@` again.

The wait ends with a note instead of an answer when the new session is deleted on its host, or when you remove the permission to use that host.
Delete the session that asked, and nothing is waited for.

Only a turn you started can do this, not a voice call. At most four sessions an agent created can be working at once, on all hosts together.
