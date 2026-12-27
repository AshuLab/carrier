import AppKit
import CarrierCore
import SwiftUI

struct Running: View {
    let snapshot: PanelSnapshot
    @Binding var selection: Selection
    let epics: EpicStore

    var body: some View {
        switch selection {
        case .carrier:
            Overview(snapshot: snapshot, selection: $selection, epics: epics)
        case .epic(let repo, let issue), .agent(let repo, let issue, _):
            // not in the snapshot (any more)
            Text(verbatim: "\(repo) #\(issue)")
        case .sessions, .session, .newSession, .terminals, .terminal, .archive, .usage:
            EmptyView()  // PanelView shows these pages
        }
    }
}

struct Overview: View {
    let snapshot: PanelSnapshot
    @Binding var selection: Selection
    let epics: EpicStore

    var body: some View {
        YourTurnView(snapshot: snapshot, selection: $selection, epics: epics)
        RunningView(snapshot: snapshot, selection: $selection)
        if snapshot.queue.isEmpty == false { UpNextView(snapshot: snapshot, selection: $selection) }
        WatchedReposView(snapshot: snapshot)
    }
}
