import CarrierCore
import CarrierUI
import SwiftUI

/// A host's section header in the sidebar's By host order (docs/adr/server/0078). It reads like a group's title, not like a section box: the host's icon as a bare glyph (never a tile, so it is not
/// taken for a session's project tile) with a dot at its lower right for how the host stands, the name, and what it says while it is not connected ("Not answering · 2 min ago", "Reading…").
/// There is no number in it. It has no fill but the faint one every row has under the pointer, and a tint of the host's color when the person gave it one (as a terminal group's header is
/// tinted). It is two points taller than its own hover actions (the More menu and the fold chevron, `IconButton.side`; `HostHeaderLine.height`), so it is not thin, and it keeps their room from the start, so the pointer never changes its height or moves what is
/// under it. Pressing the row folds it; a folded host that answers and has a session waiting for the person shows a small orange dot at the right, which the actions replace under the pointer.
/// A host whose notifications are muted keeps its place and says so with a small crossed bell after its name (tooltip and VoiceOver label: "notifications off"); the muted host's attention dot never shows. The gap above it (`SidebarMetrics.groupTop`) is the list's to put, outside the box. The + that starts a session on a host is not here yet (New session still starts on the host in use).
struct HostHeader: View {
    let host: HostLabel
    let folded: Bool
    /// A folded host with a session that waits for the person (`HostSection.attention`).
    let attention: Bool
    /// Its notifications are muted (`HostSection.muted`).
    let muted: Bool
    /// The color the person gave the host, nil for none.
    let color: HostColor?
    /// The box the host's color makes around it and what is under it (Whole host), nil for none.
    let box: HostBox?
    let setColor: (HostColor?) -> Void
    let toggle: () -> Void
    let reconnect: () -> Void
    let openSettings: () -> Void
    /// Nil for This Mac, which is never hidden.
    let hide: (() -> Void)?
    /// Mutes the host's notifications, or turns them back on; nil for This Mac, which is never muted.
    let toggleMute: (() -> Void)?
    @State private var hovered = false
    @State private var picking = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var menu: [[NativeMenuItem]] {
        var sections = [[
            NativeMenuItem(title: Copy.hostReconnect(), image: .symbol("arrow.clockwise"), action: reconnect),
            NativeMenuItem(title: Copy.terminalChangeIconColor(), image: .symbol("paintpalette"), action: { picking = true }),
            NativeMenuItem(title: Copy.hostSettings(), image: .symbol("gearshape"), action: openSettings),
        ]]
        var apart: [NativeMenuItem] = []
        if let toggleMute {
            apart.append(NativeMenuItem(title: muted ? Copy.hostUnmute() : Copy.hostMute(), image: .symbol(muted ? "bell" : "bell.slash"), action: toggleMute))
        }
        if let hide { apart.append(NativeMenuItem(title: Copy.hostHide(), image: .symbol("eye.slash"), action: hide)) }
        if apart.isEmpty == false { sections.append(apart) }
        return sections
    }

    var body: some View {
        let status = host.statusText()
        HostHeaderLine(host: host, folded: folded, attention: attention, muted: muted, color: color, box: box, hovered: hovered, menu: menu, toggle: toggle)
            .contentShape(Rectangle())
            .onTapGesture(perform: toggle)
            .onHover { hovered = $0 }
            .popover(isPresented: $picking, arrowEdge: .trailing) { HostIconPicker(host: host, color: color, setColor: setColor) }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hovered)
            .accessibilityElement(children: .contain)
            .accessibilityLabel([host.name, status].compactMap { $0 }.joined(separator: ", "))
            .accessibilityValue(attention ? Copy.hostAttention() : "")
            .accessibilityAddTraits(.isHeader)
            .accessibilityAction(named: folded ? Copy.hostUnfold(name: host.name) : Copy.hostFold(name: host.name), toggle)
    }
}

/// What a host's header draws, with the pointer's place given (`hovered`) so the same line can be looked at both ways: it is `HostHeaderLine.height` tall either way.
struct HostHeaderLine: View {
    /// Two points over the actions it holds, which are `IconButton.side`.
    static let height: CGFloat = IconButton.side + Tokens.Space.s2
    let host: HostLabel
    let folded: Bool
    let attention: Bool
    let muted: Bool
    let color: HostColor?
    let box: HostBox?
    let hovered: Bool
    let menu: [[NativeMenuItem]]
    let toggle: () -> Void
    @Environment(\.pieceTheme) private var theme

    private static let attentionColor = Color(Tokens.Status.attention)

    private var dot: Color {
        switch host.status {
        case .connected: Color.sessionDone
        case .reading: Color.secondary.opacity(0.6)
        case .notAnswering: Self.attentionColor
        }
    }

    var body: some View {
        let status = host.statusText()
        HStack(spacing: Tokens.Space.s8) {
            glyph
            Text(host.name).scaledFont(13, weight: .semibold).foregroundStyle(.primary).lineLimit(1)
            if muted { Glyph(.bellOff, size: 12).foregroundStyle(.secondary).fixedSize().help(Copy.hostMutedHelp()).accessibilityLabel(Copy.hostMuted()) }
            if let status { Text(status).sidebarFont(.detail).foregroundStyle(host.notAnswering ? Self.attentionColor : .secondary).lineLimit(1) }
            Spacer(minLength: Tokens.Space.s4)
            actions
        }
        .frame(height: Self.height)
        .padding(.leading, SidebarMetrics.inset).padding(.trailing, Tokens.Space.s4)
        .background(shape.fill(fill))
        .overlay(alignment: .trailing) { if attention { attentionDot } }
    }

    /// The row's corners, or the box's where the host has one: all four while it is folded, the top two while its sessions are under it, where the box goes on.
    private var shape: UnevenRoundedRectangle {
        guard let box else { return UnevenRoundedRectangle(cornerRadii: RectangleCornerRadii(topLeading: Tokens.Radius.control, bottomLeading: Tokens.Radius.control, bottomTrailing: Tokens.Radius.control, topTrailing: Tokens.Radius.control)) }
        return box.shape
    }

    /// No fill at rest; the faint one of every row under the pointer, or the host's color (a little stronger under the pointer) when it has one.
    private var fill: Color {
        guard let color else { return Color.primary.opacity(hovered ? 0.05 : 0) }
        return color.tint.opacity(hovered ? 0.3 : 0.22)
    }

    /// The host's icon as it is, bare, in the host's color when it has one; the dot at its lower right says how the host stands.
    private var glyph: some View {
        hostIconImage(host.icon, side: Tokens.Space.s16, theme: theme)
            .foregroundStyle(color?.textColor ?? Color.secondary)
            .overlay(alignment: .bottomTrailing) {
                Circle().fill(dot).frame(width: Tokens.Space.s6, height: Tokens.Space.s6)
                    .overlay(Circle().strokeBorder(Color(nsColor: .windowBackgroundColor), lineWidth: 1.5))
                    .offset(x: Tokens.Space.s3, y: Tokens.Space.s3)
            }
            .accessibilityHidden(true)
    }

    /// Small, orange and with no number, where the chevron is: it hides while the pointer is on the row, which has the chevron there.
    private var attentionDot: some View {
        Circle().fill(Self.attentionColor).frame(width: Tokens.Space.s8, height: Tokens.Space.s8)
            .padding(.trailing, Tokens.Space.s12).opacity(hovered ? 0 : 1).accessibilityHidden(true)
    }

    /// Their room is kept at rest, transparent and out of reach, so the row is the same height and its name the same width with or without the pointer.
    private var actions: some View {
        HStack(spacing: Tokens.Space.none) {
            NativeMenuButton { menu } label: { Glyph(.dots, size: 14).frame(width: IconButton.side, height: IconButton.side).contentShape(Rectangle()) }
                .buttonStyle(CarrierButtonStyle(.bare)).fixedSize().help(Copy.hostMore()).accessibilityLabel(Copy.hostMore())
            IconButton(icon: .chevronRight, name: folded ? Copy.hostUnfold(name: host.name) : Copy.hostFold(name: host.name), action: toggle)
                .rotationEffect(.degrees(folded ? 0 : 90))
        }
        .opacity(hovered ? 1 : 0).allowsHitTesting(hovered)
    }
}
