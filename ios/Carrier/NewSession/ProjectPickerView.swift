import CarrierCore
import CarrierUI
import SwiftUI

/// The first screen of a new session: a Scratch session (no project) on top, then the projects of every server that answers, grouped by server, with the ones a session worked in last on top and a search over all of them. A server that does not answer is listed by its state and has nothing to pick;
/// the project says where the session will run because it is under its server. Nothing is made by picking: the next screen is the first message.
struct ProjectPickerView: View {
    let picker: NewSessionPicker
    /// The color the person gave each server, by id.
    let colors: [String: HostColor]
    /// The sheet is at its full height: every project is listed. At part of it, only the recent ones and a row that opens the rest.
    @Binding var expanded: Bool
    let pick: (PickerProject) -> Void
    let scratch: (String) -> Void
    let close: () -> Void

    @State private var searchPresented = false

    var body: some View {
        @Bindable var picker = picker
        let sections = picker.sections
        let searching = picker.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        let recent = searching ? [] : recentProjects(sections)
        let listed = Set(recent.map(\.id))
        let total = sections.reduce(0) { $0 + $1.projects.count }
        // a search that no server's projects match: one empty state instead of a "no project matches" row under each server; a server that does not answer, still loads or has a problem keeps its own row
        let nothingFound = searching && sections.contains(where: noMatch) && sections.allSatisfy { noMatch($0) || $0.answers == false }
        // with nothing recent, or nothing past it, there is nothing to hold back
        let collapsed = expanded == false && recent.isEmpty == false && total > recent.count
        ThemedList {
            if sections.isEmpty == false, sections.allSatisfy({ $0.answers == false }) {
                Section {
                    Label(Copy.phoneNewSessionNoServer(), systemImage: "exclamationmark.triangle").scaledFont(14).foregroundStyle(Color(Tokens.Status.attention))
                }
            }
            if searching == false, let host = picker.scratchHost(preferring: recentProjects(sections).first?.host) {
                Section { scratchRow(host) }
            }
            if recent.isEmpty == false {
                Section {
                    ForEach(recent) { project in row(project, host: sections.count > 1 ? project.hostName : nil) }
                } header: {
                    Text(Copy.phoneNewSessionRecent()).sectionTitle()
                }
            }
            if nothingFound {
                Section { NoProjectsMatch(line: EmptyState.noResultsLine(for: picker.query.trimmingCharacters(in: .whitespacesAndNewlines))) }.listRowBackground(Color.clear)
            }
            if collapsed {
                Section { allRow(total) }
            } else {
                ForEach(nothingFound ? sections.filter { noMatch($0) == false } : sections) { section in
                    let rest = section.projects.filter { listed.contains($0.id) == false }
                    // a server whose projects are all above has no group of its own
                    if section.loading || section.note != nil || rest.isEmpty == false || section.answers == false {
                        Section {
                            content(of: section, rest)
                        } header: {
                            if sections.count == 1, recent.isEmpty == false, section.note == nil, section.answers {
                                Text(Copy.phoneNewSessionOther()).sectionTitle()
                            } else {
                                header(of: section, listing: rest.count)
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(Tokens.Space.s12)
        .contentMargins(.top, Tokens.Space.s8, for: .scrollContent)
        .navigationTitle(Copy.phoneNewSessionTitle())
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $picker.query, isPresented: $searchPresented, placement: .toolbar, prompt: Copy.projectsSearch())
        .searchMinimized()
        .onChange(of: searchPresented) { _, searching in if searching { expanded = true } }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(action: close) { Image(systemName: "xmark") }.accessibilityLabel(Copy.phoneServersClose())
            }
        }
        .task(id: picker.answering) { await picker.refresh() }
        .refreshable { await picker.refresh() }
    }

    private func noMatch(_ section: PickerSection) -> Bool {
        section.answers && section.loading == false && section.projects.isEmpty && section.note == Copy.phoneNewSessionNoMatch()
    }

    private func allRow(_ total: Int) -> some View {
        Button { expanded = true } label: {
            HStack(spacing: Tokens.Space.s8) {
                Text(Copy.phoneNewSessionAll()).scaledFont(15, weight: .medium).foregroundStyle(.primary)
                Spacer(minLength: Tokens.Space.s4)
                Text("\(total)").scaledFont(13).monospacedDigit().foregroundStyle(.secondary)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(.tertiary).accessibilityHidden(true)
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Copy.phoneNewSessionAll()), \(total)")
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder private func content(of section: PickerSection, _ projects: [PickerProject]) -> some View {
        if section.loading {
            ForEach(0..<3, id: \.self) { SkeletonRow(variant: $0) }.accessibilityLabel(section.status)
        } else if let note = section.note {
            Text(note).scaledFont(14).foregroundStyle(.secondary)
        } else {
            ForEach(projects) { row($0, host: nil) }
        }
    }

    /// The server's icon and name with, at the end, how many projects the group lists or why it has none, as the Projects groups say theirs.
    private func header(of section: PickerSection, listing count: Int) -> some View {
        let color = colors[section.id]
        return HStack(spacing: Tokens.Space.s8) {
            HostGlyph(icon: section.icon, size: 16).foregroundStyle(color?.textColor ?? Color.secondary).accessibilityHidden(true)
                // the icon is taller than the words: it takes no height, so this header is as high as one without an icon
                .frame(height: 0)
            Text(section.name).lineLimit(1)
            Spacer(minLength: Tokens.Space.s4)
            if section.answers, section.loading == false, section.note == nil {
                Text("\(count)").monospacedDigit()
            } else {
                Text(section.status).foregroundStyle(section.answers ? Color.secondary : Color(Tokens.Status.attention)).lineLimit(1)
            }
        }
        .sectionTitle()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// A session with no project, on the server of the latest project when it has them; the server is named when there are several.
    private func scratchRow(_ host: String) -> some View {
        let server = picker.hosts.count > 1 ? picker.sections.first { $0.id == host } : nil
        return Button { scratch(host) } label: {
            HStack(spacing: Tokens.Space.s12) {
                Image(systemName: "square.and.pencil").font(.system(size: 17)).foregroundStyle(.secondary).frame(width: 38, height: 38)
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(Color.primary.opacity(0.08))).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                    Text(Copy.phoneNewSessionScratch()).scaledFont(15, weight: .medium).foregroundStyle(.primary).lineLimit(1)
                    HStack(spacing: Tokens.Space.s6) {
                        Text(Copy.phoneNewSessionScratchLine()).scaledFont(12).foregroundStyle(.secondary).lineLimit(1)
                        if let server { HostPill(icon: HostGlyph(icon: server.icon, size: 10), name: server.name) }
                    }
                }
                .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
                Spacer(minLength: Tokens.Space.s4)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(.tertiary).accessibilityHidden(true)
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([Copy.phoneNewSessionScratch(), Copy.phoneNewSessionScratchLine()].joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
    }

    /// A project: its tile, its name and, under it, its repository or where it is; `host` names the server in a list that mixes them (Recent).
    private func row(_ project: PickerProject, host: String?) -> some View {
        Button { pick(project) } label: {
            HStack(spacing: Tokens.Space.s12) {
                ProjectTileView(tile: project.row.tile, side: 38)
                VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                    Text(project.row.name).scaledFont(15, weight: .medium).foregroundStyle(.primary).lineLimit(1)
                    HStack(spacing: Tokens.Space.s6) {
                        Text(project.row.repo ?? project.row.path).scaledFont(12).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        if let host { HostPill(icon: HostGlyph(icon: project.hostIcon, size: 10), name: host) }
                    }
                }
                .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
                Spacer(minLength: Tokens.Space.s4)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(.tertiary).accessibilityHidden(true)
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([project.row.name, project.row.repo, host.map { Copy.sessionOnHost(name: $0) }].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
    }
}

private extension View {
    func sectionTitle() -> some View { scaledFont(12, weight: .semibold).foregroundStyle(.secondary).textCase(nil) }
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
