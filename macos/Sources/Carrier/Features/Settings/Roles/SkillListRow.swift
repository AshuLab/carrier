import CarrierCore
import CarrierUI
import SwiftUI

/// The line under the stage rows of a role's Skills group: whose list it is (the harness and the account), how many skills it holds and when it was read, with Ask Carrier again. It is never blank: while it is being
/// read, when it could not be and when the harness did not answer (an approximate list, said in words and never in orange) it says so. Its time moves on by itself.
struct SkillListRow: View {
    let state: SkillListState?
    let askAgain: () -> Void

    var body: some View {
        if let state {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                let line = SkillListLine(state, now: context.date)
                // no `id`: it is a state of the page, not a setting the search leads to
                SettingsTabRow(title: Copy.rolesSkillListTitle(), detail: line.kind == .failed ? "" : line.text, problem: line.kind == .failed ? line.text : nil) {
                    AskAgainButton(pending: line.canAskAgain == false, action: askAgain)
                }
                .help(line.help ?? "")
                .accessibilityElement(children: .contain)
            }
        }
    }
}
