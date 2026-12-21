import CarrierCore
import CarrierUI
import SwiftUI

/// The first screen of a new session: a Scratch session (no project) on top, then the projects of every server that answers, grouped by server, with the ones a session worked in last on top and a search over all of them. A server that does not answer is listed by its state and has nothing to pick;
/// the project says where the session will run because it is under its server. Nothing is made by picking: the next screen is the first message.
struct ProjectPickerView: View {
    let picker: NewSessionPicker
    /// The color the person gave each server, by id.
    let colors: [String: HostColor]
    let pick: (PickerProject) -> Void
    let scratch: (String) -> Void
    let close: () -> Void

    var body: some View {
        @Bindable var picker = picker
        let sections = picker.sections
        let searching = picker.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        List {
            if sections.isEmpty == false, sections.allSatisfy({ $0.answers == false }) {
                Section {
                    Label(Copy.phoneNewSessionNoServer(), systemImage: "exclamationmark.triangle").scaledFont(14).foregroundStyle(Color(Tokens.Status.attention))
                }
            }
            if searching == false, let host = picker.scratchHost(preferring: recentProjects(sections).first?.host) {
                Section { scratchRow(host) }
            }
            if searching == false, case let recent = recentProjects(sections), recent.isEmpty == false {
                Section {
                    ForEach(recent) { project in row(project, host: project.hostName) }
                } header: {
                    Label { Text(Copy.phoneNewSessionRecent()) } icon: { Glyph(.history, size: 12) }.sectionTitle()
                }
            }
            ForEach(sections) { section in
                Section {
                    content(of: section)
                } header: {
                    header(of: section)
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(Tokens.Space.s12)
        .smoothly(value: sections)
        .navigationTitle(Copy.phoneNewSessionTitle())
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $picker.query, prompt: Copy.projectsSearch())
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(action: close) { Image(systemName: "xmark") }.accessibilityLabel(Copy.phoneServersClose())
            }
        }
        .task(id: picker.answering) { await picker.refresh() }
        .refreshable { await picker.refresh() }
    }

    @ViewBuilder private func content(of section: PickerSection) -> some View {
        if section.loading {
            ForEach(0..<3, id: \.self) { SkeletonRow(variant: $0) }.accessibilityLabel(section.status)
        } else if let note = section.note {
            Text(note).scaledFont(14).foregroundStyle(.secondary)
        } else {
            ForEach(section.projects) { row($0, host: nil) }
        }
    }

    /// The server's name and icon with its state: a dot for how it stands, and "3 projects" or why it has none at the end.
    private func header(of section: PickerSection) -> some View {
        let color = colors[section.id]
        return HStack(spacing: Tokens.Space.s8) {
            HostGlyph(icon: section.icon, size: 18).foregroundStyle(color?.textColor ?? Color.secondary)
                .overlay(alignment: .bottomTrailing) {
                    Circle().fill(section.answers ? Color.sessionDone : Color(Tokens.Status.attention)).frame(width: Tokens.Space.s8, height: Tokens.Space.s8)
                        .overlay(Circle().strokeBorder(Color(.systemGroupedBackground), lineWidth: 2)).offset(x: Tokens.Space.s3, y: Tokens.Space.s3)
                }
                .accessibilityHidden(true)
            Text(section.name).scaledFont(15, weight: .bold).foregroundStyle(.primary).lineLimit(1)
            Spacer(minLength: Tokens.Space.s4)
            Text(section.status).scaledFont(12, weight: .medium).foregroundStyle(section.answers ? Color.secondary : Color(Tokens.Status.attention)).lineLimit(1)
        }
        .textCase(nil)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// A session with no project, on the server of the latest project when it has them; the server is named when there are several.
    private func scratchRow(_ host: String) -> some View {
        let server = picker.hosts.count > 1 ? picker.sections.first { $0.id == host } : nil
        return Button { scratch(host) } label: {
            HStack(spacing: Tokens.Space.s12) {
                Image(systemName: "square.and.pencil").font(.system(size: 17)).foregroundStyle(.secondary).frame(width: ProjectIcon.size, height: ProjectIcon.size)
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(Color.primary.opacity(0.08))).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                    Text(Copy.phoneNewSessionScratch()).scaledFont(16, weight: .medium).foregroundStyle(.primary).lineLimit(1)
                    HStack(spacing: Tokens.Space.s6) {
                        Text(Copy.phoneNewSessionScratchLine()).scaledFont(12).foregroundStyle(.secondary).lineLimit(1)
                        if let server { HostPill(icon: HostGlyph(icon: server.icon, size: 10), name: server.name) }
                    }
                }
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
                ProjectTileView(tile: project.row.tile)
                VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                    Text(project.row.name).scaledFont(16, weight: .medium).foregroundStyle(.primary).lineLimit(1)
                    HStack(spacing: Tokens.Space.s6) {
                        Text(project.row.repo ?? project.row.path).scaledFont(12).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        if let host { HostPill(icon: HostGlyph(icon: project.hostIcon, size: 10), name: host) }
                    }
                }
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
