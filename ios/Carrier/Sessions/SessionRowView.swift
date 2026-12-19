import CarrierCore
import CarrierUI
import SwiftUI

/// A session in the list, as the Mac's row says it and as much as a phone's width keeps: the project as a tile that carries the working ring, the title, under it where it works, the agents it used and the
/// server when the list mixes them, and at the right what the person needs to know first ("Needs you", "Done", when it comes back, or how long ago). It is solid: the controls above it are the glass.
/// It opens nothing yet, so it is no button and has no chevron. `note` is the line an archived session adds (when the clock deletes it).
struct SessionRowView: View {
    let row: SessionRow
    /// The list's group is not the session's workspace (every order but By host), so the row names it.
    let showsWorkspace: Bool
    /// The server to say after the place, as a pill: in a list that mixes servers where no section says it.
    var host: HostLabel?
    let now: Date
    var note: String?
    @Environment(\.dynamicTypeSize) private var typeSize
    private static let attention = Color(Tokens.Status.attention)

    var body: some View {
        let content = SessionRowContent(row, showsWorkspace: showsWorkspace, parts: SessionRowParts(pullRequest: false, diff: false), now: now)
        HStack(alignment: .top, spacing: Tokens.Space.s12) {
            tile
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s8) {
                    Text(row.title).scaledFont(15, weight: .medium).lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                    Spacer(minLength: Tokens.Space.s4)
                    trailing(content)
                }
                details(content)
                if let note {
                    Text(note).scaledFont(12).foregroundStyle(row.kept ? Self.attention : .secondary).lineLimit(1)
                }
            }
        }
        .padding(.vertical, Tokens.Space.s2)
        // a server that does not answer keeps its rows as they were, dimmed and with no motion
        .opacity(row.stale ? 0.5 : row.archived ? 0.6 : 1)
        .overlay(alignment: .leading) { unreadDot }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(content))
    }

    private var tile: some View {
        let project = projectTile(name: row.workspace, colorKey: projectColorKey(row.base))
        let color: Color = if case .hashed(let index) = project.color { ProjectIcon.palette[index % ProjectIcon.palette.count] } else { ProjectIcon.palette[0] }
        let initials = if case .initials(let letters) = project.content { letters } else { projectInitials(row.workspace) }
        return ProjectIcon(
            initials: initials, color: color, working: row.isWorking && row.stale == false, background: row.isWorking && row.state != .working && row.stale == false, scratch: row.scratch, solid: true)
    }

    /// The small dot that says a session answered and was not opened since, in the margin of the row.
    @ViewBuilder private var unreadDot: some View {
        if row.status == .unread && row.archived == false {
            Circle().fill(Color.sessionDone).frame(width: Tokens.Space.s8, height: Tokens.Space.s8).offset(x: -Tokens.Space.s14).accessibilityHidden(true)
        }
    }

    /// What the row says at the right of the title: "Needs you" while it waits for a permission or an answer, when a snoozed one comes back, "Done" and how long ago once it answered unread, else the age of its last activity.
    @ViewBuilder private func trailing(_ content: SessionRowContent) -> some View {
        Group {
            if let until = row.snoozedUntil {
                Text(snoozeWhen(until, now: now)).foregroundStyle(.tertiary)
            } else if row.state == .waiting && row.stale == false {
                Text(Copy.sessionStatusNeedsYou()).fontWeight(.medium).foregroundStyle(Self.attention)
            } else if row.status == .unread, let age = content.age {
                Text("\(Text(Copy.sessionDone()).fontWeight(.medium).foregroundStyle(Color.sessionDone)) \(Text(age).foregroundStyle(.tertiary))")
            } else if let age = content.age {
                Text(age).foregroundStyle(row.isWorking ? Color.thought : Color(.tertiaryLabel))
            }
        }
        .scaledFont(12).monospacedDigit().lineLimit(1).fixedSize()
    }

    private func details(_ content: SessionRowContent) -> some View {
        HStack(spacing: Tokens.Space.s6) {
            if content.providers.isEmpty == false {
                HStack(spacing: Tokens.Space.s2) {
                    ForEach(content.providers.prefix(3), id: \.self) { ProviderMark(name: $0, size: 12) }
                }
            }
            if let workspace = content.workspace {
                Text(workspace).lineLimit(1).layoutPriority(1)
                if content.place != nil { Text("·") }
            }
            if let place = content.place { placeView(place) }
            if let host { HostPill(icon: HostGlyph(icon: host.icon, size: 10), name: host.name, answering: host.notAnswering == false).layoutPriority(2) }
        }
        .scaledFont(12).foregroundStyle(.secondary)
    }

    private func placeView(_ place: SessionPlace) -> some View {
        HStack(spacing: Tokens.Space.s3) {
            switch place {
            case .branch(let name):
                Glyph(.gitBranch, size: 11)
                Text(name).lineLimit(1).truncationMode(.middle)
            case .baseFolder, .scratchFolder:
                Glyph(.folder, size: 11)
                Text(place.folderWords() ?? "").lineLimit(1)
            }
        }
    }

    /// What VoiceOver says: the title, the state in words, where it works, the server, the agents and when.
    private func spoken(_ content: SessionRowContent) -> String {
        let state: String? = switch row.state {
        case .working: Copy.sessionStatusWorking()
        case .waiting: Copy.sessionNeedsAttention()
        case .idle, .done: row.isWorking ? Copy.sessionWaitingBackground() : row.status == .unread ? Copy.sessionDone() : nil
        }
        let place: String? = switch content.place {
        case .branch(let name)?: name
        case let folder: folder?.folderWords()
        }
        let age: String? = row.snoozedUntil.map { Copy.sessionSnoozedBack(when: snoozeWhen($0, now: now)) } ?? content.age.map { _ in spokenAge(row.updatedAt, now: now) }
        let server = host.map { Copy.sessionOnHost(name: $0.name) }
        return ([row.title, state, row.workspace, place, server, note] + [content.processesSpoken()] + content.providers + [age]).compactMap { $0 }.joined(separator: ", ")
    }
}

/// A server's icon as the glyph the person gave it, or Carrier's mark for the default one.
struct HostGlyph: View {
    let icon: HostIcon
    var size: CGFloat = 16

    var body: some View {
        if let app = icon.appIcon { Glyph(app, size: size) } else { BrandMark().frame(width: size, height: size) }
    }
}
