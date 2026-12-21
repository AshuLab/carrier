import CarrierCore
import CarrierUI
import SwiftUI

/// The projects of one host, pushed from its page: the Projects tab's rows, each opening its project's page.
struct HostProjectsPage: View {
    let host: String
    let list: SessionsList
    let picker: NewSessionPicker

    var body: some View {
        let section = picker.sections.first { $0.id == host }
        let counts = projectCounts(section.map { [$0] } ?? [], sessions: list.allRows)
        List {
            Section {
                if let note = section?.note {
                    Text(note).scaledFont(14).foregroundStyle(.secondary)
                } else {
                    ForEach(section?.projects ?? []) { ProjectRowView(project: $0, sessions: counts[$0.id] ?? 0) }
                }
            }
            .listRowBackground(ServersView.card)
        }
        .listStyle(.insetGrouped)
        .contentMargins(.top, Tokens.Space.s8, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .themedWindowBackground()
        .navigationTitle(Copy.phoneProjectsTitle())
        .navigationBarTitleDisplayMode(.inline)
    }
}
