import CarrierCore
import CarrierUI
import SwiftUI

/// The bar that floats at the bottom of every tab's root page: one Liquid Glass capsule with an icon for each tab (no words, VoiceOver has them), and beside it, apart, a round glass button for the main action:
/// New session, which on the Servers tab becomes Add server. A tap on New session opens the project picker; holding it offers the latest projects and a Scratch session, to start with no picker. Sessions carries the orange count of those that need the person, Servers the amber dot of a server that needs them.
struct FloatingTabBar: View {
    @Binding var selected: PhoneTab
    let needYou: Int
    let serverProblem: Bool
    let newSession: () -> Void
    let addServer: () -> Void
    /// What holding New session offers: the latest projects (with their server's name when there are several servers) and the server a Scratch session starts on, nil when none can start one.
    var recents: [PickerProject] = []
    var showsServers = false
    var scratchHost: String?
    var startIn: (PickerProject) -> Void = { _ in }
    var startScratch: (String) -> Void = { _ in }
    @Namespace private var selection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// What the bar's height is: what a scroll view under it keeps free is this and the gap around it.
    static let height: CGFloat = 62
    /// The sizes of the system's own floating tab bar (measured on iOS 27): its height, the selected pill and the icons.
    private static let icon: CGFloat = 26
    private static let gap: CGFloat = 10
    /// How much closer to the screen's bottom edge than the safe area the bar sits (`RootShell` moves it).
    static let lowered: CGFloat = 16

    var body: some View {
        GlassEffectContainer(spacing: Self.gap) {
            HStack(spacing: Self.gap) {
                HStack(spacing: 0) { ForEach(PhoneTab.allCases) { item($0) } }
                    .padding(.horizontal, Tokens.Space.s4)
                    .frame(height: Self.height)
                    .glassEffect(.regular, in: Capsule())
                    .accessibilityElement(children: .contain)
                action
            }
        }
        .padding(.horizontal, Tokens.Space.s16)
        .padding(.bottom, Tokens.Space.s8)
    }

    private func item(_ tab: PhoneTab) -> some View {
        let on = selected == tab
        return Button {
            withSmooth { selected = tab }
        } label: {
            Glyph(tab.icon, size: Self.icon)
                .foregroundStyle(on ? Color.accentColor : Color.primary.opacity(0.7))
                .frame(maxWidth: 70).frame(height: 54)
                .background {
                    if on { Capsule().fill(Color.primary.opacity(0.1)).matchedGeometryEffect(id: "selected", in: selection) }
                }
                .overlay(alignment: .topTrailing) { mark(tab) }
                .frame(height: Self.height).contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.label(needYou: needYou, serverProblem: serverProblem))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// The orange count on Sessions and the amber dot on Servers, at the icon's top right.
    @ViewBuilder private func mark(_ tab: PhoneTab) -> some View {
        if tab == .sessions, needYou > 0 {
            Text(needYou > 99 ? "99+" : "\(needYou)").scaledFont(10, weight: .bold).foregroundStyle(.white).padding(.horizontal, Tokens.Space.s4)
                .frame(minWidth: 16, minHeight: 16).background(Capsule().fill(Color(Tokens.Status.attention))).offset(x: -Tokens.Space.s10, y: Tokens.Space.s4)
        } else if tab == .servers, serverProblem {
            Circle().fill(Color(Tokens.Status.attention)).frame(width: 9, height: 9).offset(x: -Tokens.Space.s14, y: Tokens.Space.s10)
        }
    }

    /// The round button: its icon changes with the tab, and so does what it does. New session is a menu whose tap is the picker, and a plain button when it has nothing to offer.
    @ViewBuilder private var action: some View {
        let adding = selected == .servers
        Group {
            if adding {
                Button(action: addServer) { actionIcon(adding: true) }
            } else if recents.isEmpty, scratchHost == nil {
                Button(action: newSession) { actionIcon(adding: false) }
            } else {
                Menu { held } label: { actionIcon(adding: false) } primaryAction: { newSession() }
                    .menuIndicator(.hidden).menuOrder(.fixed)
            }
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(Color.accentColor).interactive(), in: Circle())
        .smoothly(value: adding)
        .accessibilityLabel(adding ? Copy.phoneAddServer() : Copy.phoneNewSessionTitle())
    }

    private func actionIcon(adding: Bool) -> some View {
        ZStack {
            if adding {
                Glyph(.server, size: Self.icon).overlay(alignment: .bottomTrailing) {
                    Glyph(.plus, size: 12, bold: true).padding(1.5).background(Circle().fill(Color.accentColor)).offset(x: 5, y: 4)
                }
                .moving(.scale(scale: 0.6).combined(with: .opacity))
            } else {
                Glyph(.plus, size: Self.icon, bold: true).moving(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .foregroundStyle(.white)
        .frame(width: Self.height, height: Self.height).contentShape(Circle())
    }

    /// What holding New session shows: the latest projects, then Scratch session; the projects' part is left out when there are none.
    @ViewBuilder private var held: some View {
        if recents.isEmpty == false {
            Section(Copy.phoneNewSessionStartIn()) {
                ForEach(recents) { project in
                    Button { startIn(project) } label: {
                        Text(project.row.name)
                        if showsServers { Text(project.hostName) }
                    }
                }
            }
        }
        if let scratchHost {
            Section {
                Button { startScratch(scratchHost) } label: {
                    Text(Copy.phoneNewSessionScratch())
                    Text(Copy.phoneNewSessionScratchLine())
                }
            }
        }
    }
}
