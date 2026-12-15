import CarrierCore
import CarrierUI
import SwiftUI

/// What a host whose projects could not be read says under its heading in the sheet that chooses where to work: an `AlertView` (warning) with the symbol that says what the problem is, a
/// short title, one plain sentence that says what to do and names the host, and the button that does it (Reconnect for a host that does not answer, Try again for the rest). The words come
/// from `HostReadProblem`; the button stays disabled while it runs, so a second press does not start a second read.
struct HostProblemCard: View {
    let problem: HostReadProblem
    /// The host's name as the person knows it.
    let host: String
    let act: () async -> Void
    @State private var working = false

    var body: some View {
        AlertView(.warning, icon: problem.icon, title: problem.title(), line: problem.line(host: host))
            .actions {
                Button(problem.actionTitle()) {
                    working = true
                    Task {
                        await act()
                        working = false
                    }
                }
                .disabled(working)
                .accessibilityLabel(problem.actionLabel(host: host))
            }
    }
}
