import CarrierCore
import CarrierUI
import SwiftUI

/// What stands where a page of This Mac's server would be when the server does not give its values (ADR 0080): the sessions service is not answering, or the file has a problem the engine would refuse (`config.problem`), said in words and never with the
/// values of an earlier read. With the service down it offers to start it, as the Server page does, and asks again when it is up. Nothing while the page has a value or has not asked yet.
struct ServerReadNotice<Value: Equatable & Sendable>: View {
    let read: ServerRead<Value>
    /// Asks the server again: after it was started.
    let retry: () -> Void

    var body: some View {
        if let note = read.note() {
            SettingsGroup(title: "") {
                VStack(alignment: .leading, spacing: Tokens.Space.s8) {
                    ProblemLine(text: note)
                    if read.hostIsDown {
                        Button(Copy.serverStart()) { SessionsHostStarter.shared.startThisMac { _ in retry() } }
                            .buttonStyle(SecondaryCapsuleButtonStyle())
                    }
                }
            }
        }
    }
}
