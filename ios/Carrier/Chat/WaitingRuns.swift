import CarrierCore
import CarrierUI
import SwiftUI

/// The provider runs a session started that wait for the person, over its message box: the run's approval is answered in the run, and the session stays blocked until it is. Each one opens that run's chat by the same
/// navigation as a row of the list (a run is no row of it). They come from the server's list (`SessionRecord.children`, `HandedOverLists`), which a change notice reads again, so a run goes from here once it is answered.
/// Only the waiting ones: the rest of the runs is for the list of runs.
struct WaitingRuns: View {
    let parent: SessionKey
    let connection: HostConnection?

    var body: some View {
        let waiting = HandedOverLists(of: parent.id, in: connection?.sessions?.active ?? []).runs.waiting
        if waiting.isEmpty == false {
            VStack(spacing: Tokens.Space.s8) {
                ForEach(waiting) { run in
                    NavigationLink(value: SessionKey(host: parent.host, id: run.id)) {
                        AlertView(.warning, icon: .exclamation, title: run.title.isEmpty ? Copy.chatReferenceUntitled() : run.title, line: run.state.words())
                            .actions { Glyph(.chevronRight, size: 12).foregroundStyle(.secondary) }
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel([run.agent, run.title.isEmpty ? Copy.chatReferenceUntitled() : run.title, run.state.words()].joined(separator: ", "))
                    .accessibilityAddTraits(.isButton)
                }
            }
            .padding(.horizontal, Tokens.Space.s12)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
