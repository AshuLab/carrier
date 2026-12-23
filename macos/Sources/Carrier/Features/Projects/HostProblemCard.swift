import CarrierCore
import CarrierUI
import SwiftUI

/// What a host whose projects could not be read says under its heading in the sheet that chooses where to work: a `RetryCard` with the symbol that says what the problem is, a
/// short title, one plain sentence that says what to do and names the host, and the button that does it (Reconnect for a host that does not answer, Try again for the rest). The words come
/// from `HostReadProblem`.
struct HostProblemCard: View {
    let problem: HostReadProblem
    /// The host's name as the person knows it.
    let host: String
    let act: () async -> Void

    var body: some View {
        RetryCard(icon: problem.icon, title: problem.title(), line: problem.line(host: host), button: problem.actionTitle(), buttonName: problem.actionLabel(host: host), act: act)
    }
}
