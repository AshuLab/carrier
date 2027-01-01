import CarrierCore
import CarrierUI
import SwiftUI

/// The foot of the sidebar on a wide screen: Fleet, which turns the sidebar into its list, and Projects, Remote Hosts and Settings, which open beside the sessions (a second tap goes back to the conversation), and the round button apart: New session, or Add Remote Host with the hosts open, as in the tab bar.
struct SidebarFoot: View {
    @Binding var tab: PhoneTab
    let serverProblem: Bool
    /// The epics that wait for the person.
    let epicsWaiting: Int
    let icon: (PhoneTab) -> Image
    let actionIcon: Image
    let act: () -> Void

    var body: some View {
        HStack(spacing: Tokens.Space.s8) {
            HStack(spacing: Tokens.Space.none) {
                place(.fleet)
                place(.projects)
                place(.servers)
                place(.settings)
            }
            .padding(Tokens.Space.s4)
            .glassSurface(.regular.interactive(), flat: Color.themeRaised, in: Capsule())
            Spacer(minLength: 0)
            Button(action: act) { actionIcon.frame(width: 52, height: 52).contentShape(Circle()) }
                .buttonStyle(.plain)
                .glassSurface(.regular.interactive(), flat: Color.themeRaised, in: Circle())
                .hoverEffect()
                .named(actionName, actionIcon)
                .keyboardShortcut("n")
        }
        .padding(.horizontal, Tokens.Space.s16).padding(.vertical, Tokens.Space.s8)
    }

    private var actionName: String { tab == .servers ? Copy.phoneAddServer() : PhoneTab.action.label }

    private func place(_ place: PhoneTab) -> some View {
        let open = tab == place
        return Button { tab = open ? .sessions : place } label: {
            icon(place)
                .foregroundStyle(open ? Color.accentColor : .primary)
                .frame(width: 48, height: 44)
                .background { if open { Capsule().fill(Color.primary.opacity(0.08)) } }
                .overlay(alignment: .topTrailing) {
                    if place == .fleet, epicsWaiting > 0 {
                        Text("\(epicsWaiting)").font(.system(size: 11, weight: .bold)).monospacedDigit().foregroundStyle(Color.onAttention)
                            .padding(.horizontal, Tokens.Space.s4).frame(minWidth: 17, minHeight: 17).background(Capsule().fill(Color(Tokens.Status.attention))).padding(Tokens.Space.s2)
                    }
                    if place == .servers, serverProblem { Circle().fill(Color(Tokens.Status.attention)).frame(width: 9, height: 9).padding(Tokens.Space.s8) }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .hoverEffect()
        .named(place.label, icon(place))
        .accessibilityValue(place == .servers && serverProblem ? Copy.phoneHostsNeedAttention() : place == .fleet && epicsWaiting > 0 ? Copy.phoneFleetWaiting(count: epicsWaiting) : "")
        .accessibilityAddTraits(open ? .isSelected : [])
    }
}

private extension View {
    /// A button with no words: its name for VoiceOver, and large under a long press when the text is.
    func named(_ name: String, _ icon: Image) -> some View {
        accessibilityLabel(name).accessibilityShowsLargeContentViewer { Label { Text(name) } icon: { icon } }
    }
}
