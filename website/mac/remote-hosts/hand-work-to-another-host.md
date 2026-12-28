# Hand work to another host

> Draft. To add (unreleased): the answer of the new session coming back to the one that asked.

An agent can start a session on another of your hosts: to free this Mac, to use an account only that machine has, or to go on with the laptop closed.
It can use only a host you allowed. You allow one by naming it with `@` in your message.

Ask for it in your message: "have `@Astra` build it on `@Mac mini`".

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

## What is not pushed

The other machine has only what was pushed.
When the task is about work that is not pushed, the agent says so and asks before it pushes, and the task it sends names the branch or pull request.

## What comes back

Nothing yet: the session that asked is not told when the new one finishes, and cannot read or stop it.
Follow it on its host.

Only a turn you started can do this, not a voice call. At most four sessions an agent created can be working at once, on all hosts together.
