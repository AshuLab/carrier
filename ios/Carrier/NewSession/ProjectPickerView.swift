import CarrierCore
import CarrierUI
import SwiftUI

/// The sheet that picks where a new session runs: the projects of every server in one list by last use, a project of several servers on one row (`NewSessionPicker.groups`), the server to
/// narrow it to at the top right, and floating at the foot the search with a round `+` beside it (a session with no project, a folder to open, a new project).
/// A server that does not answer, is still read, has a problem or has no projects says so under the list. Picking makes nothing on a server.
struct ProjectPickerView: View {
    let picker: NewSessionPicker
    /// The color the person gave each server, by id.
    let colors: [String: HostColor]
    /// The project the draft is on, ticked, when the sheet changes one.
    var current: String?
    /// The sheet is at its full height, as it is while the search has the keyboard.
    @Binding var expanded: Bool
    let pick: (NewChatChoice) -> Void
    /// Open folder and New project, on the server chosen: the sheet pushes their screens.
    let open: (PickerRoute.Start) -> Void
    let close: () -> Void

    @FocusState private var searching: Bool
    /// What the `+` asked for while several servers could do it, until the person says which.
    @State private var asking: Asking?

    private enum Asking { case folder, newProject }

    var body: some View {
        @Bindable var picker = picker
        let sections = picker.sections
        let words = picker.query.trimmingCharacters(in: .whitespacesAndNewlines)
        let groups = picker.groups
        let asked = sections.filter { picker.narrowed == nil || $0.id == picker.narrowed }
        // one empty state for a search that no server's projects match; a server that does not answer says so under it
        let nothingFound = words.isEmpty == false && groups.isEmpty && asked.contains(where: \.unmatched) && asked.allSatisfy { $0.unmatched || $0.answers == false }
        let mixed = picker.narrowed == nil && picker.hosts.count > 1
        ThemedList {
            if sections.isEmpty == false, sections.allSatisfy({ $0.answers == false }) {
                Section {
                    Label(Copy.phoneNewSessionNoServer(), systemImage: "exclamationmark.triangle").scaledFont(14).foregroundStyle(Color(Tokens.Status.attention))
                }
            }
            if groups.isEmpty == false {
                Section {
                    ForEach(groups) { group in
                        ProjectPickerRow(
                            group: group, colors: colors, mixed: mixed, serverName: mixed ? picker.serverName(of: group.latest) : nil, current: current,
                            pick: { pick(.project($0)) })
                    }
                }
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
        .contentMargins(.top, Tokens.Space.s8, for: .scrollContent)
        .scrollDismissesKeyboard(.immediately)
        .floatingFoot { foot }
        .navigationTitle(Copy.phoneNewSessionTitle())
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: searching) { _, now in if now { expanded = true } }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(action: close) { Image(systemName: "xmark") }.accessibilityLabel(Copy.phoneServersClose())
            }
            if picker.hosts.count > 1 {
                ToolbarItem(placement: .topBarTrailing) { serverMenu }
            }
        }
        .task(id: picker.answering) { await picker.refresh() }
        .refreshable { await picker.refresh() }
    }

    private var foot: some View {
        @Bindable var picker = picker
        return HStack(spacing: Tokens.Space.s10) {
            GlassSearchField(text: $picker.query, prompt: Copy.projectsSearch(), size: .touch, focus: $searching)
                .submitLabel(.search).autocorrectionDisabled().textInputAutocapitalization(.never)
            if picker.scratchTarget != nil || picker.folderHosts.isEmpty == false { plus }
        }
    }

    /// Whose projects the list shows: every server's, or one's.
    private var serverMenu: some View {
        @Bindable var picker = picker
        let name = picker.hosts.first { $0.id == picker.narrowed }?.name ?? Copy.phoneNewSessionAllMachines()
        return Menu {
            Picker(Copy.sessionsFilterHost(), selection: $picker.server) {
                Text(Copy.phoneNewSessionAllMachines()).tag(String?.none)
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

    /// The other ways to start a session: with no project, in a folder of a server, in a new project.
    private var plus: some View {
        let scratch = picker.scratchTarget
        let server = scratch == picker.mainHost ? nil : picker.hosts.first { $0.id == scratch }?.name
        let targets = picker.folderHosts
        return Menu {
            if let scratch {
                Button { pick(.scratch(host: scratch)) } label: {
                    Text(Copy.phoneNewSessionScratch())
                    Text([Copy.phoneNewSessionScratchLine(), server].compactMap { $0 }.joined(separator: " · "))
                    Image(systemName: "square.and.pencil")
                }
            }
            if targets.isEmpty == false {
                Button { ask(.folder, of: targets) } label: {
                    Text(Copy.projectsOpenFolderTitle())
                    Text(Copy.phoneNewSessionOpenFolderLine())
                    Image(systemName: "folder")
                }
                Button { ask(.newProject, of: targets) } label: {
                    Text(Copy.projectsNewTitle())
                    Text(Copy.phoneNewSessionNewProjectLine())
                    Image(systemName: "folder.badge.plus")
                }
            }
        } label: {
            FloatingRoundLabel(symbol: "plus")
        }
        .menuOrder(.fixed)
        .accessibilityLabel(Copy.phoneNewSessionMore())
        .confirmationDialog(Copy.phoneNewSessionWhichMachine(), isPresented: Binding(get: { asking != nil }, set: { if $0 == false { asking = nil } }), titleVisibility: .visible, presenting: asking) { what in
            ForEach(targets, id: \.id) { host in
                Button(host.name) { start(what, on: host.id) }
            }
        }
    }

    /// Acts at once on the only server that can, else asks which.
    private func ask(_ what: Asking, of targets: [PickerHost]) {
        if targets.count == 1 { start(what, on: targets[0].id) } else { asking = what }
    }

    private func start(_ what: Asking, on host: String) {
        searching = false
        open(what == .folder ? .folder(host: host) : .newProject(host: host))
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
}
