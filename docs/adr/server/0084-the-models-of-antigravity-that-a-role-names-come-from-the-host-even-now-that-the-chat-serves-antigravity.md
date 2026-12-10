# 0084 - The models of Antigravity that a role names come from the host, even now that the chat serves Antigravity

- Status: accepted; amends [0079](0079-a-host-says-its-own-models-and-accounts.md) (only its section "Models of a harness with no chat adapter")
- Date: 2026-12-10

## Context

[0079](0079-a-host-says-its-own-models-and-accounts.md) gave Antigravity (`agy`) a request of its own, `harnessModels { harness: 'agy' }`, because no chat served it: `chatAgentsOf` left its accounts out, so there was no agent to start and ask `agentOptions`, and the app had been running `agy models` itself.
Release 0.30.0 added an Antigravity chat adapter (`src/sessions/agy.ts`), and `chatAgentsOf` now lists every account, Antigravity's included.
The premise of that section, "a harness that no chat serves", is false.

The reason for the request did not go away with it.
A role (and a step of a failover chain) names an Antigravity model by its full id, with the level of reasoning inside it (`gemini-4-argon-low`).
The chat adapter lists the family and the level apart: the family is the model (`gemini-4-argon`) and the level is the option `effort` (`low`, `medium`, `high`), which the adapter works out from the suffixes of the ids its session lists (`familiesOf`).
So `agentOptions` for an Antigravity agent does not give a role the id it writes.

## Decision

`harnessModels { harness: 'agy' }` and `src/sessions/harness-models.ts` stay as [0079](0079-a-host-says-its-own-models-and-accounts.md) built them: the host runs `agy models` with the account's own program and the environment it runs chats with, parses the `id<TAB>label` lines and says the full ids a role writes.
What changes is the reason, not the request: it is no longer "no chat serves this harness" but "what the chat lists is not what a role writes".

The rest of 0079 holds as it was written.
The app runs nothing to learn anything about a host, and keeps the models by host and harness in the same store as the offers, under the same revision.
The families and levels of the picker's slider are still drawn by the app from the full ids, since the level is part of the id the role writes.
The harness stays an enum, `agy` the only value.
A request that names `claude` is still refused as invalid, because for Claude and Codex the chat lists what a role writes.
A harness whose chat lists its models apart from what a role writes adds a value and a parser.

## Alternatives considered

Folding the models of a role into `agentOptions`, now that an Antigravity agent exists.
`agentOptions` names a chat agent and starts it in a folder of nobody's to ask it what it lists, and a role is not an agent; a field to switch it would put two requests of different cost and cause under one name, as 0079 already said.
It would also still answer family and level apart.

Dropping `harnessModels` and writing 0079's section again as if nothing changed.
The decision is right, but its stated premise is false, and an accepted record whose reason is wrong sends the next reader to remove the request.
A new record says why it stays and leaves 0079 as it was written.

## Consequences

No code changes with this record: the request, the parser, the store and the picker are what 0079 describes.
Antigravity has two lists on a host that have different shapes on purpose: the chat's (family and `effort`, through `agentOptions`) and the role's (full ids, through `harnessModels`).
A change to how `agy` names its models touches both, and each has its own tests.
The host still runs a program to answer `harnessModels` (the app does not), and it still refuses with `models.noAccount`, `models.failed` or `models.timedOut` when it cannot.
It amends only the section "Models of a harness with no chat adapter" of [0079](0079-a-host-says-its-own-models-and-accounts.md), which is not edited beyond its status line.
