import CarrierCore
import CarrierUI
import SwiftUI

extension EnvironmentValues {
    /// The sidebar beside this screen already says which hosts need the person.
    @Entry var sidebarSaysNotices = false
}

extension View {
    /// The dock and the message box as wide as the feed's column, centred on a wide screen.
    func chatColumn() -> some View { frame(maxWidth: FeedLayout.widest).frame(maxWidth: .infinity) }
}

/// The foot of the sidebar on a wide screen: Projects, Remote Hosts and Settings, which open beside the sessions (a second tap goes back to the conversation), and New session apart.
struct SidebarFoot: View {
    @Binding var tab: PhoneTab
    let serverProblem: Bool
    let icon: (PhoneTab) -> Image
    let newSession: () -> Void

    var body: some View {
        HStack(spacing: Tokens.Space.s8) {
            HStack(spacing: Tokens.Space.none) {
                place(.projects)
                place(.servers)
                place(.settings)
            }
            .padding(Tokens.Space.s4)
            .glassSurface(.regular.interactive(), flat: Color.themeRaised, in: Capsule())
            Spacer(minLength: 0)
            Button(action: newSession) { icon(.action).frame(width: 52, height: 52).contentShape(Circle()) }
                .buttonStyle(.plain)
                .glassSurface(.regular.interactive(), flat: Color.themeRaised, in: Circle())
                .accessibilityLabel(PhoneTab.action.label)
                .keyboardShortcut("n")
        }
        .padding(.horizontal, Tokens.Space.s16).padding(.vertical, Tokens.Space.s8)
        // the rows fade out under the foot, as the feed does under the message box
        .background {
            Rectangle().fill(.regularMaterial)
                .mask(LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .init(x: 0.5, y: 0.4)))
                .padding(.top, -Tokens.Space.s16).ignoresSafeArea(.container, edges: .bottom).allowsHitTesting(false)
        }
    }

    private func place(_ place: PhoneTab) -> some View {
        let open = tab == place
        return Button { tab = open ? .sessions : place } label: {
            icon(place)
                .foregroundStyle(open ? Color.accentColor : .primary)
                .frame(width: 56, height: 44)
                .background { if open { Capsule().fill(Color.primary.opacity(0.08)) } }
                .overlay(alignment: .topTrailing) {
                    if place == .servers, serverProblem { Circle().fill(Color(Tokens.Status.attention)).frame(width: 9, height: 9).padding(Tokens.Space.s8) }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(place.label)
        .accessibilityValue(place == .servers && serverProblem ? Copy.phoneHostsNeedAttention() : "")
        .accessibilityAddTraits(open ? .isSelected : [])
    }
}
