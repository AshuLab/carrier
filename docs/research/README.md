# Research

The evidence behind the specs and ADRs: spikes, measurements and reading of primary sources, each as it stood on its date.
Folders hold the code or mockups of a spike and are linked from the document that uses them.

- [autonomous-ship-review](autonomous-ship-review.md): autonomous ship with iterative review (2026-10-14).
- [working-document](working-document.md): the first working document of the autonomous epic orchestrator (2026-10-15).
- [agent-containers](agent-containers.md): Claude and Codex inside containers on macOS (2026-10-15).
- [agent-forge](agent-forge.md): Agent Forge as an identity provider (2026-10-15).
- [headless-agents](headless-agents.md): Claude and Codex in headless mode (2026-10-15).
- [logging-panel](logging-panel.md): logging without breaking the terminal panel (2026-10-15).
- [shared-root](shared-root.md): a root folder shared with Solve (2026-10-15).
- [antigravity](antigravity.md): Antigravity (`agy`) as a third harness (2026-10-17).
- [macos-app](macos-app.md): slice progress, finding Node, notifications, stop and the control socket for the first macOS app (2026-10-19).
- [claude-subagent-attribution](claude-subagent-attribution.md): tying a Claude subagent message to a lane and a slice (2026-10-19).
- [antigravity-stream](antigravity-stream.md): Antigravity's `stream-json` event shapes (2026-10-21).
- [antigravity-chat](antigravity-chat.md): what `agy acp` answers for a chat, and how T3 Code uses it (2026-12-09).
- [codex-exec-stream](codex-exec-stream.md): Codex's `exec --json` event shapes (2026-10-21).
- [interactive-resume](interactive-resume.md): resuming interactively a session the engine started headless (2026-10-21).
- [macos-app-command-script](macos-app-command-script.md): a generated `.command` script in Terminal, iTerm2, Ghostty and Warp (2026-10-21).
- [macos-app-data-engine](macos-app-data-engine.md): what the macOS app design needs from the engine (2026-10-21).
- [macos-app-data-github](macos-app-data-github.md): the GitHub and git data behind the macOS app design (2026-10-21).
- [macos-app-files-overlap-cost](macos-app-files-overlap-cost.md): the cost of the "also in lane" warning on a large repository (2026-10-21).
- [macos-app-github-graphql](macos-app-github-graphql.md): GitHub GraphQL queries with the Forge bot token (2026-10-21).
- [macos-app-login-item](macos-app-login-item.md): starting the ad hoc signed app at login (2026-10-21).
- [macos-app-swiftui](macos-app-swiftui.md): building the macOS app design in SwiftUI (2026-10-21).
- [agent-usage-limit-signals](agent-usage-limit-signals.md): usage-limit signals of Codex and Antigravity, and an `agy` login check (2026-10-27).
- [chat-spike](chat-spike.md): the Claude and Codex chat paths against the real tools (2026-10-27).
- [in-app-sessions](in-app-sessions.md): talking to the agent of your choice inside the app (2026-10-27).
- [sidebar-structure-spike](sidebar-structure-spike.md): whether the new sidebar fits the native `List(.sidebar)` (2026-10-27).
- [sparkle-auto-update](sparkle-auto-update.md): Sparkle auto-update for an ad hoc signed, Homebrew-installed app (2026-11-11).
- [codexbar-usage-fetching](codexbar-usage-fetching.md): how CodexBar, T3 Code and Paradev fetch usage and scan history (2026-11-12).
- [dictation-chunked-partials](dictation-chunked-partials.md): partial text from a fast model that does not stream (2026-11-12).
- [global-dictation-input](global-dictation-input.md): the global shortcut, the focus of another app and the paste with the clipboard kept (2026-11-16).
- [t3-code-provider-switching](t3-code-provider-switching.md): how T3 Code switches provider in a thread and delegates to other agents (2026-11-16).
- [chat-agents-latest-versions-and-mcp-permissions](chat-agents-latest-versions-and-mcp-permissions.md): the latest Claude and Codex, and how the chat MCP's tools are approved and timed (2026-11-16).
- [switch-and-delegate-spike](switch-and-delegate-spike.md): what the spike found about handoffs, one tool asking for approval, permission levels and usage limits (2026-11-16).
- [allowances-after-lowering-a-session](allowances-after-lowering-a-session.md): what a person allowed still runs after the session's permission is lowered, unless the conversation is reopened (2026-12-11).
- [chat-subagents](chat-subagents.md): a real chat session with subagents, what the SDK sends and the two questions the epic left open (2026-11-17).
- [macos-performance-baseline](macos-performance-baseline.md): CPU, memory, launch and `usage` of the macOS app on 0.13.1, measured with the signposts of #1115 (2026-11-19).
- [session-titles-model-and-prompt](session-titles-model-and-prompt.md): which local model and system message write session titles, measured on LM Studio (2026-11-21).
- [chat-subagent-failed](chat-subagent-failed.md): a real failed chat subagent, what its `task_notification` carries and what its block should show (2026-11-26).
- [theme-gallery-lazyhgrid](theme-gallery-lazyhgrid.md): whether SwiftUI's horizontal grid gives the theme gallery its three rows, the cut column, the arrows and the scroll to the chosen cell (2026-11-26).
- [epic-worktree-from-the-projects-clone](epic-worktree-from-the-projects-clone.md): where `ship` puts its lane worktrees when an epic runs in a worktree of the project's clone, which `solve` the engine runs, and what a second epic of the repository meets (2026-12-01).
- [skill-listing-hooks-and-antigravity](skill-listing-hooks-and-antigravity.md): whether listing skills runs Codex's hooks (it does not) and how Antigravity is asked for its skills (`agy -p "/skills"`) (2026-12-03).
- [sessions-opening-and-use](sessions-opening-and-use.md): where the time goes when a session opens and is used, and whether the sessions list slows `events` (2026-12-14).
- [where-the-feed-can-be-cut](where-the-feed-can-be-cut.md): where the feed of a conversation can be cut at the messages of the person, and what a cut carries (2026-12-14).
- [lazyvstack-or-nstableview](lazyvstack-or-nstableview.md): whether the conversation's list stays on `LazyVStack` or moves to an `NSTableView`, with a prototype and its figures (2026-12-15).
- [textkit-2-one-message](textkit-2-one-message.md): one message of the conversation drawn, selected and copied with TextKit 2 and layout fragments, and two ways of building it measured at 5,000 messages (2026-12-14).
- [bun-aot](bun-aot.md): the engine compiled with Bun AOT against Node, measured on Carrier's own code (2026-12-18).
