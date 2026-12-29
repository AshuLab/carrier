import CarrierCore
import CarrierUI
import SwiftUI

/// Fixture mode's showcase of the views that assemble the chat's feed (a run of steps, a live one, a failed one, a hand over, what came back, a preparation), reached from the Remote Hosts tab's last rows; not a product screen.
/// They are the Mac's views, in `CarrierUI`: the feed's own slice puts them in the chat as they are. `--fixture-feed-at <steps|live|failed|handover|handback|prep>` scrolls to that section, for a screenshot.
struct FeedShowcase: View {
    struct Route: Hashable {}

    /// Opened to start with: the first run and its shell and edit calls.
    @State private var flipped: Set<String> = ["s/s2", "s/s3"]
    @State private var failedFlipped: Set<String> = []
    @State private var liveFlipped: Set<String> = []

    private static func rows(_ events: String) -> [FeedRow] {
        let decoded = try? JSONDecoder().decode([ChatEvent].self, from: Data(events.utf8))
        return chatFeed(decoded ?? [], working: false)
    }

    private static func group(_ events: String) -> (id: String, group: ToolGroup)? {
        for case .tools(let id, let group) in rows(events) { return (id, group) }
        return nil
    }

    private static let steps = group("""
    [{"id":1,"at":1000,"kind":"reasoning","text":"The test fails on the retry: read the code first, then fix it."},
     {"id":2,"at":2000,"kind":"tool_start","callId":"s1","tool":"Read","arg":"src/login/session.ts"},
     {"id":3,"at":2600,"kind":"tool_end","callId":"s1","tool":"Read","status":"ok","output":["export function open() {","  return fetch(url)","}"]},
     {"id":4,"at":3000,"kind":"tool_start","callId":"s2","tool":"Bash","arg":"pnpm test login --reporter verbose --run"},
     {"id":5,"at":6000,"kind":"tool_end","callId":"s2","tool":"Bash","status":"ok","output":["> carrier@1.0.0 test","> vitest login","","RUN  v3.1.0 /Users/dev/carrier","","  ok src/login/session.test.ts (4 tests) 12ms","  ok src/login/index.test.ts (9 tests) 31ms","","Tests  13 passed (13)","Duration  1.2s"]},
     {"id":6,"at":6500,"kind":"tool_start","callId":"s3","tool":"Edit","arg":"src/login/session.ts"},
     {"id":7,"at":7000,"kind":"tool_end","callId":"s3","tool":"Edit","status":"ok","output":["--- a/src/login/session.ts","+++ b/src/login/session.ts","@@ -1,3 +1,5 @@"," export function open() {","-  return fetch(url)","+  const response = await fetch(url, { retries: 3 })","+  return response.json()"," }"]},
     {"id":8,"at":7500,"kind":"assistant","text":"Done."}]
    """)

    private static let failed = group("""
    [{"id":20,"at":1000,"kind":"tool_start","callId":"f1","tool":"Bash","arg":"pnpm test login"},
     {"id":21,"at":3000,"kind":"tool_end","callId":"f1","tool":"Bash","status":"err","output":["FAIL src/login/session.test.ts","  expected 200, received 500"]},
     {"id":22,"at":3500,"kind":"tool_start","callId":"f2","tool":"Edit","arg":"src/login/locked.ts"},
     {"id":23,"at":4000,"kind":"tool_end","callId":"f2","tool":"Edit","status":"err","output":["The file changed on disk since it was read."]},
     {"id":24,"at":4500,"kind":"assistant","text":"Two calls failed."}]
    """)

    /// When the live run began: a few seconds ago, so its timers read as a run that goes now.
    private static let began = Int(Date().timeIntervalSince1970 * 1000) - 7_000

    private static let live = group("""
    [{"id":30,"at":\(began),"kind":"tool_start","callId":"l1","tool":"Read","arg":"src/login/session.ts"},
     {"id":31,"at":\(began + 500),"kind":"tool_end","callId":"l1","tool":"Read","status":"ok","output":["export function open() {"]},
     {"id":32,"at":\(began + 1000),"kind":"tool_start","callId":"l2","tool":"Bash","arg":"pnpm test login"}]
    """)

    private static let handed = rows("""
    [{"id":40,"at":1000,"kind":"tool_start","callId":"h1","tool":"mcp__carrier-sessions__session_create","arg":"{\\"task\\": \\"Write the docs for the sessions between sessions\\"}"},
     {"id":41,"at":1400,"kind":"tool_end","callId":"h1","tool":"mcp__carrier-sessions__session_create","status":"ok","output":["{\\"sessionId\\": \\"b4000000-0000-4000-8000-00000000000a\\"}"]},
     {"id":42,"at":3000,"kind":"tool_start","callId":"h2","tool":"mcp__carrier-sessions__provider_run_start","arg":"{\\"task\\": \\"Review the diff and tell me the risks\\", \\"account\\": \\"codex\\"}"},
     {"id":43,"at":3400,"kind":"tool_end","callId":"h2","tool":"mcp__carrier-sessions__provider_run_start","status":"ok","output":["{\\"runId\\": \\"b4000000-0000-4000-8000-0000000000d1\\"}"]}]
    """)

    private static let back = rows("""
    [{"id":50,"at":1000,"kind":"handback","session":"b4000000-0000-4000-8000-0000000000d1","title":"Review the diff and tell me the risks","run":true,"outcome":"ok","answer":"Two minor risks: the **migration** is not reversible, and the retry reuses a stale id."},
     {"id":51,"at":2000,"kind":"handback","session":"b4000000-0000-4000-8000-00000000000b","title":"Plan the migration of the sessions schema","run":false,"outcome":"needs_you","answer":"Bash git push origin main"},
     {"id":52,"at":3000,"kind":"handback","session":"b4000000-0000-4000-8000-00000000000a","title":"Write the docs for the sessions between sessions","run":false,"outcome":"failed","answer":"It stopped: not logged in"}]
    """)

    private static let preparing = preparationGroups(
        (try? JSONDecoder().decode([ChatEvent].self, from: Data("""
        [{"id":60,"at":1000,"kind":"step","step":"clone","status":"done"},
         {"id":61,"at":2000,"kind":"step","step":"worktree","status":"done"},
         {"id":62,"at":3000,"kind":"step","step":"agent","status":"running"}]
        """.utf8))) ?? [], preparation: .running)

    private static let prepared = preparationGroups(
        (try? JSONDecoder().decode([ChatEvent].self, from: Data("""
        [{"id":70,"at":1000,"kind":"step","step":"worktree","status":"done"},
         {"id":71,"at":2000,"kind":"step","step":"agent","status":"done"},
         {"id":72,"at":9000,"kind":"assistant","text":"Ready."}]
        """.utf8))) ?? [], preparation: nil)

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Space.s16) {
                    section("A run of steps", id: "steps") {
                        if let run = Self.steps { ChatToolGroupView(id: "s", group: run.group, startsOpen: true, flipped: $flipped) }
                    }
                    section("The run in progress", id: "live") {
                        if let run = Self.live { ChatToolGroupView(id: "l", group: run.group, live: true, since: Self.began, flipped: $liveFlipped) }
                        if let run = Self.live { ChatToolGroupView(id: "w", group: run.group, live: true, waiting: true, since: Self.began, flipped: $liveFlipped) }
                    }
                    section("A run with failed steps", id: "failed") {
                        if let run = Self.failed { ChatToolGroupView(id: "f", group: run.group, startsOpen: true, flipped: $failedFlipped) }
                    }
                    section("What the agent handed over", id: "handover") {
                        ForEach(Self.handed) { row in
                            if case .handedOver(let id, let reach) = row { DelegationCard(reach: reach, host: ServerChoice.thisMacID, rowId: id) }
                        }
                    }
                    section("What came back", id: "handback") {
                        ForEach(Self.back) { row in
                            if case .handedBack(let id, let back) = row {
                                HandBackRow(back: back, host: ServerChoice.thisMacID, rowId: id, arrives: false) { AnyView(Text((try? AttributedString(markdown: $0)) ?? AttributedString($0)).scaledFont(12)) }
                            }
                        }
                    }
                    section("The preparation of a session", id: "prep") {
                        ForEach(Self.preparing + Self.prepared) { group in
                            PreparationGroupView(group: group, failed: false, refusal: nil, retry: {}, cancel: {})
                        }
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .task {
                let arguments = CommandLine.arguments
                if let at = arguments.firstIndex(of: "--fixture-feed-at"), arguments.indices.contains(at + 1) { proxy.scrollTo(arguments[at + 1], anchor: .top) }
            }
        }
        .environment(\.solidSurfaces, true) // as in the chat's feed
        .themedWindowBackground()
        .navigationTitle("The feed's work")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func section<Content: View>(_ title: String, id: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            Text(title).scaledFont(13, weight: .semibold).foregroundStyle(.secondary)
            content()
        }
        .id(id)
    }
}
