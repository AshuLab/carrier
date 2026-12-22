import CarrierCore
import CarrierUI
import SwiftUI

/// A server that does not answer, in a list that has no header for it (one server, or a sort that mixes them): what is wrong in orange and, when the person can act on it (a token to give, a version to update), the way to its page.
struct HostProblemRow: View {
    let host: HostLabel
    let now: Date
    let open: () -> Void

    var body: some View {
        HStack(spacing: Tokens.Space.s8) {
            Label(text, systemImage: "exclamationmark.triangle").scaledFont(13).foregroundStyle(Color(Tokens.Status.attention))
            if let problem = host.problem {
                Spacer(minLength: Tokens.Space.s4)
                Button(problem.actionTitle, action: open).buttonStyle(.borderless).scaledFont(13, weight: .semibold)
            }
        }
    }

    private var text: String {
        host.problem.map { Copy.phoneHostProblem(name: host.name, problem: $0.words(now: now)) } ?? host.stripText(now: now)
    }
}

extension ServerStanding {
    /// What the action that opens a server's page says for this state, which is where its token is given or its update told.
    var actionTitle: String {
        switch self {
        case .needsToken: Copy.phoneHostEnterToken()
        case .blocked: Copy.phoneHostViewServer()
        default: Copy.phoneHostHowToUpdate()
        }
    }
}
