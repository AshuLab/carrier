import CarrierCore
import CarrierUI
import SwiftUI

/// The sheet that picks where a new session runs: the projects of every server in one list by last use (`pickerList`), the server to narrow it to at the top right, and at the foot the search with `+` beside it, whose menu starts a session with no project.
/// A server that does not answer, is still read, has a problem or has no projects says so under the list. A row names its server only when it is not the main one (`NewSessionPicker.mainHost`: the first of the person's servers). Picking makes nothing on a server.
struct ProjectPickerView: View {
    let picker: NewSessionPicker
    /// The color the person gave each server, by id.
    let colors: [String: HostColor]
    /// The project the draft is on, ticked, when the sheet changes one.
    var current: String?
    /// The sheet is at its full height, as it is while the search has the keyboard.
    @Binding var expanded: Bool
    let pick: (NewChatChoice) -> Void
    let close: () -> Void

    @State private var searchPresented = false

    var body: some View {
        @Bindable var picker = picker
        let sections = picker.sections
        let words = picker.query.trimmingCharacters(in: .whitespacesAndNewlines)
        let projects = pickerList(sections, server: picker.narrowed)
        let asked = sections.filter { picker.narrowed == nil || $0.id == picker.narrowed }
        // one empty state for a search that no server's projects match; a server that does not answer says so under it
        let nothingFound = words.isEmpty == false && projects.isEmpty && asked.contains(where: \.unmatched) && asked.allSatisfy { $0.unmatched || $0.answers == false }
        ThemedList {
            if sections.isEmpty == false, sections.allSatisfy({ $0.answers == false }) {
                Section {
                    Label(Copy.phoneNewSessionNoServer(), systemImage: "exclamationmark.triangle").scaledFont(14).foregroundStyle(Color(Tokens.Status.attention))
                }
            }
            if projects.isEmpty == false {
                Section { ForEach(projects) { row($0) } }
            }
            if nothingFound {
                Section { NoProjectsMatch(line: EmptyState.noResultsLine(for: words)) }.listRowBackground(Color.clear)
            }
            ForEach(pickerNotices(sections, server: picker.narrowed)) { section in
                Section {
                    content(of: section)
                } header: {
                    header(of: section)
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(Tokens.Space.s12)
        // the rows fade under the search and the + instead of stopping at a bar
        .scrollEdgeEffectStyle(.soft, for: .bottom)
        .contentMargins(.top, Tokens.Space.s8, for: .scrollContent)
        .navigationTitle(Copy.phoneNewSessionTitle())
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $picker.query, isPresented: $searchPresented, placement: .toolbar, prompt: Copy.projectsSearch())
        .onChange(of: searchPresented) { _, searching in if searching { expanded = true } }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(action: close) { Image(systemName: "xmark") }.accessibilityLabel(Copy.phoneServersClose())
            }
            if picker.hosts.count > 1 {
                ToolbarItem(placement: .topBarTrailing) { serverMenu }
            }
            DefaultToolbarItem(kind: .search, placement: .bottomBar)
            if let host = picker.scratchTarget {
                // the + draws its own accent circle: a `glassProminent` menu apart from the search opens but its rows take no tap (iOS 27.3)
                ToolbarSpacer(.fixed, placement: .bottomBar)
                ToolbarItem(placement: .bottomBar) { moreMenu(scratch: host) }.sharedBackgroundVisibility(.hidden)
            }
        }
        .task(id: picker.answering) { await picker.refresh() }
        .refreshable { await picker.refresh() }
    }

    /// Whose projects the list shows: every server's, or one's.
    private var serverMenu: some View {
        @Bindable var picker = picker
        let name = picker.hosts.first { $0.id == picker.narrowed }?.name ?? Copy.projectsAllHosts()
        return Menu {
            Picker(Copy.sessionsFilterHost(), selection: $picker.server) {
                Text(Copy.projectsAllHosts()).tag(String?.none)
                ForEach(picker.hosts, id: \.id) { Text($0.name).tag(String?.some($0.id)) }
            }
        } label: {
            HStack(spacing: Tokens.Space.s4) {
                Text(name).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).accessibilityHidden(true)
            }
        }
        .accessibilityLabel(Copy.sessionsFilterHost())
        .accessibilityValue(name)
    }

    /// The other ways to start a session: for now the one with no project.
    private func moreMenu(scratch host: String) -> some View {
        let server = host == picker.mainHost ? nil : picker.hosts.first { $0.id == host }?.name
        return Menu {
            Button { pick(.scratch(host: host)) } label: {
                Text(Copy.phoneNewSessionScratch())
                Text([Copy.phoneNewSessionScratchLine(), server].compactMap { $0 }.joined(separator: " · "))
                Image(systemName: "square.and.pencil")
            }
        } label: {
            Image(systemName: "plus").font(.system(size: 19, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 48, height: 48).background(Circle().fill(Color.accentColor)).contentShape(Circle())
        }
        .accessibilityLabel(Copy.phoneNewSessionMore())
    }

    @ViewBuilder private func content(of section: PickerSection) -> some View {
        if section.loading {
            ForEach(0..<3, id: \.self) { SkeletonRow(variant: $0) }.accessibilityLabel(section.status)
        } else if let note = section.note {
            Text(note).scaledFont(14).foregroundStyle(.secondary)
        }
    }

    /// The server's icon and name with, at the end, why it has no projects in the list, as the Projects groups say theirs.
    private func header(of section: PickerSection) -> some View {
        let color = colors[section.id]
        return HStack(spacing: Tokens.Space.s8) {
            HostGlyph(icon: section.icon, size: 16).foregroundStyle(color?.textColor ?? Color.secondary).accessibilityHidden(true)
                // the icon is taller than the words: it takes no height, so this header is as high as one without an icon
                .frame(height: 0)
            Text(section.name).lineLimit(1)
            Spacer(minLength: Tokens.Space.s4)
            if section.answers == false || section.loading || section.note != nil {
                Text(section.status).foregroundStyle(section.answers ? Color.secondary : Color(Tokens.Status.attention)).lineLimit(1)
            }
        }
        .scaledFont(12, weight: .semibold).foregroundStyle(.secondary).textCase(nil)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// A project: its tile, its name and, under it, its repository or where it is, with its server when that is not the main one.
    private func row(_ project: PickerProject) -> some View {
        let server = picker.serverName(of: project)
        let chosen = project.id == current
        return Button { pick(.project(project)) } label: {
            HStack(spacing: Tokens.Space.s12) {
                ProjectTileView(tile: project.row.tile, side: 38)
                VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                    Text(project.row.name).scaledFont(15, weight: .medium).foregroundStyle(.primary).lineLimit(1)
                    HStack(spacing: Tokens.Space.s6) {
                        Text(project.row.repo ?? project.row.path).scaledFont(12).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        if let server { HostPill(icon: HostGlyph(icon: project.hostIcon, size: 10), name: server) }
                    }
                }
                .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
                Spacer(minLength: Tokens.Space.s4)
                if chosen {
                    Image(systemName: "checkmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.accentColor).accessibilityHidden(true)
                }
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([project.row.name, project.row.repo, server.map { Copy.sessionOnHost(name: $0) }].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
    }
}

/// A project's tile as the sessions' rows draw it: its own color (or the palette's at its index), its mark or its initials, solid.
struct ProjectTileView: View {
    let tile: ProjectTile
    var side: CGFloat = ProjectIcon.size

    var body: some View {
        let color: Color = switch tile.color {
        case .named(let named): named.color
        case .hashed(let index): ProjectIcon.palette[index % ProjectIcon.palette.count]
        }
        switch tile.content {
        case .initials(let letters): ProjectIcon(initials: letters, color: color, side: side, solid: true)
        case .mark(let icon): ProjectIcon(initials: "", color: color, mark: icon, side: side, solid: true)
        }
    }
}
