import CarrierCore
import CarrierUI
import SwiftUI

/// A server's header in the list by host: its icon (in the color the person gave it) with a dot for how it stands, its name and what it says while it is not connected ("not answering · 2 minutes ago"), the ⋯ menu
/// and the chevron that folds it. A folded server that answers and holds a session that waits for the person shows a small orange dot, so folding does not hide a "Needs you".
struct HostHeaderView: View {
    let section: HostSection
    let color: HostColor?
    let fold: () -> Void
    let reconnect: () -> Void
    let viewServer: () -> Void
    let hide: () -> Void
    private static let attention = Color(Tokens.Status.attention)

    private var host: HostLabel { section.host }

    private var dot: Color {
        switch host.status {
        case .connected: Color.sessionDone
        case .reading: Color(.tertiaryLabel)
        case .notAnswering: Self.attention
        }
    }

    var body: some View {
        HStack(spacing: Tokens.Space.s4) {
            Button(action: fold) {
                HStack(spacing: Tokens.Space.s8) {
                    HostGlyph(icon: host.icon, size: 18)
                        .foregroundStyle(color?.textColor ?? Color.secondary)
                        .overlay(alignment: .bottomTrailing) {
                            Circle().fill(dot).frame(width: Tokens.Space.s8, height: Tokens.Space.s8)
                                .overlay(Circle().strokeBorder(Color(.systemGroupedBackground), lineWidth: 2)).offset(x: Tokens.Space.s3, y: Tokens.Space.s3)
                        }
                        .accessibilityHidden(true)
                    Text(host.name).scaledFont(15, weight: .bold).foregroundStyle(.primary).lineLimit(1)
                    if let status = host.phoneStatusText() {
                        Text(status).scaledFont(12, weight: .medium).foregroundStyle(host.notAnswering ? Self.attention : .secondary).lineLimit(1)
                    }
                    Spacer(minLength: Tokens.Space.s4)
                    if section.attention { Circle().fill(Self.attention).frame(width: Tokens.Space.s8, height: Tokens.Space.s8).accessibilityHidden(true) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel([host.name, host.phoneStatusText()].compactMap { $0 }.joined(separator: ", "))
            .accessibilityValue(section.attention ? Copy.hostAttention() : "")
            .accessibilityHint(section.folded ? Copy.hostUnfold(name: host.name) : Copy.hostFold(name: host.name))
            Menu {
                if let problem = host.problem {
                    Button(action: viewServer) { Label(problem.actionTitle, systemImage: problem == .needsToken ? "key" : problem == .blocked ? "hand.raised" : "arrow.down.circle") }
                }
                Button(action: reconnect) { Label(Copy.hostReconnect(), systemImage: "arrow.clockwise") }
                Button(action: viewServer) { Label(Copy.phoneHostViewServer(), systemImage: "server.rack") }
                Button(action: hide) { Label(Copy.phoneHostHide(), systemImage: "eye.slash") }
            } label: {
                Glyph(.dots, size: 16).foregroundStyle(.secondary).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(Copy.hostMore())
            Button(action: fold) {
                Glyph(.chevronRight, size: 14).foregroundStyle(.secondary).rotationEffect(.degrees(section.folded ? 0 : 90)).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // the name's own button folds the same: one stop for VoiceOver, the chevron is for the finger
            .accessibilityHidden(true)
        }
        .textCase(nil)
        .foregroundStyle(.primary)
    }
}

/// The workspace a group of rows belongs to, as a quiet label over them.
struct WorkspaceLabel: View {
    let title: String

    var body: some View {
        HStack(spacing: Tokens.Space.s4) {
            Glyph(.folder, size: 12)
            Text(title).lineLimit(1)
        }
        .scaledFont(12, weight: .semibold).foregroundStyle(.secondary).textCase(nil)
    }
}
