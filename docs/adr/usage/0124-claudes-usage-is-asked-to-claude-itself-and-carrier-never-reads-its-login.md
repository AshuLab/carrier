# 0124 - Claude's usage is asked to Claude itself, and Carrier never reads its login

- Status: accepted
- Date: 2026-12-28
- Supersedes: [0026](0026-claude-usage-reads-the-login-from-the-keychain-and-never-refreshes-it.md)

## Context

[0026](0026-claude-usage-reads-the-login-from-the-keychain-and-never-refreshes-it.md) read Claude Code's access token from its credentials file or the macOS Keychain and called Anthropic's usage endpoint with it.
Anthropic's [legal page](https://code.claude.com/docs/en/legal-and-compliance), read on 2026-12-28, says that developers "may not collect, store, or intermediate Claude.ai credentials or session tokens".
Reading the token for one request may or may not be that, and the risk is the person's account, not Carrier's.
Orca reads it the same way and T3 Code only for its reset credits; both have an open issue about it.

## Decision

**No part of Carrier reads a Claude login.**
The probe starts the person's own `claude` through the Agent SDK and asks it for the limits (`usage_EXPERIMENTAL_MAY_CHANGE_DO_NOT_RELY_ON_THIS_API_YET`), as T3 Code does for its limits.
Claude makes the request with its own login.
The prompt never yields, so no turn runs and nothing is spent; hooks are off, no MCP server starts and no session is kept.
The probes of Codex and Antigravity already asked their own CLI, so now all of them do.

**The app calls the agent "Claude".**
The [branding rules of the Agent SDK](https://code.claude.com/docs/en/agent-sdk/overview#branding-guidelines) do not permit "Claude Code" as the name of an agent in a product.
Words about the program itself (how to install it) keep its name.

## Consequences

- macOS no longer asks the person to allow a read of the Keychain.
- A probe takes about 1 to 4 seconds and starts a process; the answer is still kept for a minute.
- An account on an API key or a cloud provider says it has no plan limits, instead of saying no login was found.
- The SDK marks the call as experimental, so an update of it can break the probe, which then says the answer was not understood.
