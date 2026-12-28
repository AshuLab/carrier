import CarrierCore
import CarrierUI
import SwiftUI

/// The projects of one host, pushed from its page: the Projects tab's rows, each opening its project's page, or what to do when it has none.
struct HostProjectsPage: View {
    let host: String
    let list: SessionsList
    let picker: NewSessionPicker

    var body: some View {
        let section = picker.sections.first { $0.id == host }
        let counts = projectCounts(section.map { [$0] } ?? [], sessions: list.allRows)
        ThemedList {
            if let section {
                if section.answers == false {
                    Section { EmptyStateView(icon: .warning, title: section.status, line: Copy.phoneHostCheckLine()).frame(maxWidth: .infinity) }.listRowBackground(Color.clear)
                } else if section.hasNone {
                    Section { HostProjectRows(section: section, counts: counts) }.listRowBackground(Color.clear)
                } else {
                    Section { HostProjectRows(section: section, counts: counts) }
                }
            }
        }
        .listStyle(.insetGrouped)
        .contentMargins(.top, Tokens.Space.s8, for: .scrollContent)
        .navigationTitle(Copy.phoneProjectsTitle())
        .navigationBarTitleDisplayMode(.inline)
    }
}
