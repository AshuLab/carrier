import Foundation

// What a fixture host (FixtureHosts) asks the person in a session of `hosts.json` that has `fixtureApproval`: `permission` (a command, with the provider's choices), `question` (an `AskUserQuestion` of two questions, one pick and several),
// `plan` (the plan to approve, with its text as the argument) or `subagent` (a permission asked by a provider run, a session another one started: give the entry a `parentSessionId` too; the list leaves it out and its parent's `children` say it needs the person, as the real host's do, and the person answers it like any other). The session waits for the answer; `answer` records it and the turn goes on (`FixtureChats`).

extension ApprovalCard {
    public static func fixture(_ kind: String) -> ApprovalCard? {
        guard let data = try? JSONSerialization.data(withJSONObject: FixtureApprovals.event(kind).merging(["id": 1, "at": 0]) { kept, _ in kept }),
              let event = try? JSONDecoder().decode(ChatEvent.self, from: data) else { return nil }
        return pendingApprovals(chatFeed([event], pending: [FixtureApprovals.id])).first
    }
}

enum FixtureApprovals {
    /// The id of the approval these sessions ask, one at a time.
    static let id = "fixture-approval"

    /// The `approval` event of a kind, as the provider's own golden files have it.
    static func event(_ kind: String) -> [String: Any] {
        var event: [String: Any] = ["kind": "approval", "approvalId": id]
        switch kind {
        case "question":
            event["tool"] = "AskUserQuestion"
            event["choices"] = [choice("allow", "Send answers", true), choice("deny", "Skip", false)]
            event["questions"] = [
                [
                    "question": "Which chevron stays for all the cards?", "header": "Chevron", "multiSelect": false,
                    "options": [
                        ["label": "CardChevron", "description": "Rotates in 0.12 s; LogChevron is deleted.", "preview": "CardChevron(open: open)"],
                        ["label": "LogChevron", "description": "Smaller, no background."],
                    ],
                ],
                [
                    "question": "Which cards move first?", "header": "Order", "multiSelect": true,
                    "options": [
                        ["label": "The tools group", "description": "The one the feed shows most."],
                        ["label": "Delegation", "description": "Its card has the most states."],
                        ["label": "Setup", "description": "Only shown on a new session."],
                    ],
                ],
            ] as [[String: Any]]
        case "plan":
            event["tool"] = "ExitPlanMode"
            event["arg"] = """
                Unify into FoldCard

                1. Move LeadView to CarrierUI.
                2. Migrate the tools group: the header, the steps and the running line.
                3. Migrate delegation and setup, which draw their own chevrons today.
                4. Delete LogChevron and the helpers only it used.
                5. Check the lazy feed: a recycled row keeps its open state by id.
                6. Run the Mac's tests and look at every state in the Components window.

                Risk: the lazy feed recycles rows, so a card that keeps its open state in the row would lose it on scroll. The state moves to the feed's own set of open ids first.
                """
            event["choices"] = [choice("acceptEdits", "Approve and accept edits", true), choice("default", "Approve, ask on each edit", true), choice("keepPlanning", "Keep planning", false)]
        default:
            event["tool"] = "Bash"
            event["arg"] = "pnpm test:integration --filter auth"
            event["choices"] = [choice("accept", "Yes", true), choice("acceptForSession", "Yes, and do not ask again for pnpm test", true), choice("decline", "No, and tell it what to do", false)]
        }
        return event
    }

    private static func choice(_ id: String, _ label: String, _ allow: Bool) -> [String: Any] { ["id": id, "label": label, "allow": allow] }
}
