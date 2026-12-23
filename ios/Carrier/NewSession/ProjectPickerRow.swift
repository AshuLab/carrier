import CarrierCore
import CarrierUI
import SwiftUI

/// A project of the picker's list: its tile, its name and repository, and the server it is on. A project of several servers has a chip for each under them: a tap on a chip picks
/// that server's folder, a tap anywhere else on the row the one used last (or the one the draft is on, when this is its project).
struct ProjectPickerRow: View {
    let group: ProjectGroup
    /// The color the person gave each server, by id.
    let colors: [String: HostColor]
    /// The list shows several servers' projects: a row of several has its chips, a row of one names its server when it is not the main one (`serverName`).
    let mixed: Bool
    let serverName: String?
    /// The folder the draft is on, ticked, when the sheet changes one.
    let current: String?
    let pick: (PickerProject) -> Void

    private static let tile: CGFloat = 38

    private var chips: Bool { mixed && group.places.count > 1 }
    private var drafted: PickerProject? { group.places.first { $0.id == current } }
    private var shown: PickerProject { drafted ?? group.latest }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            row
            // over the row and not inside it: a button holds no button
            if chips { servers.padding(.leading, Self.tile + Tokens.Space.s12) }
        }
    }

    private var row: some View {
        let project = group.latest
        let chosen = drafted != nil
        let server = chips ? nil : serverName
        return Button { pick(shown) } label: {
            HStack(spacing: Tokens.Space.s12) {
                ProjectTileView(tile: project.row.tile, side: Self.tile)
                VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                    Text(project.row.name).scaledFont(15, weight: .medium).foregroundStyle(.primary).lineLimit(1)
                    Text(project.row.repo ?? project.row.path).scaledFont(12).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    // the chips' room: the row is as tall as with them
                    if chips { servers.hidden().accessibilityHidden(true) }
                }
                .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
                Spacer(minLength: Tokens.Space.s4)
                if let server { HostPill(icon: HostGlyph(icon: project.hostIcon, size: 10), name: server) }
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

    private var servers: some View {
        FlowLayout(spacing: Tokens.Space.s6) {
            ForEach(group.places) { place in
                Button { pick(place) } label: { chip(place) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(place.hostName), \(place.row.name)")
                    .accessibilityAddTraits(place.id == current ? .isSelected : [])
            }
        }
    }

    private func chip(_ place: PickerProject) -> some View {
        Badge {
            HStack(spacing: Tokens.Space.s5) {
                HostGlyph(icon: place.hostIcon, size: 11).foregroundStyle(colors[place.host]?.textColor ?? Color.secondary).accessibilityHidden(true)
                Text(place.hostName).scaledFont(12, weight: .medium).lineLimit(1)
            }
            .padding(.horizontal, Tokens.Space.s2).padding(.vertical, Tokens.Space.s3)
        }
        // a finger's room around the capsule
        .padding(.vertical, Tokens.Space.s6).contentShape(Rectangle())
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
