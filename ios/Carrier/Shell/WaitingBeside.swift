import CarrierCore
import CarrierUI
import SwiftUI

/// The other sessions that wait for the person, while the sidebar that says so is out of sight.
struct WaitingBeside {
    let count: Int
    let show: () -> Void
}

extension EnvironmentValues {
    @Entry var waitingBeside: WaitingBeside?
}

extension View {
    /// How many other sessions need the person, in the chat's bar beside the sidebar's button; a tap opens the sidebar.
    func saysWaitingBeside() -> some View { modifier(SaysWaitingBeside()) }
}

private struct SaysWaitingBeside: ViewModifier {
    @Environment(\.waitingBeside) private var waiting

    func body(content: Content) -> some View {
        content.toolbar {
            if let waiting, waiting.count > 0 {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: waiting.show) { Badge("\(waiting.count)", tone: .warning, style: .solid) }
                        .accessibilityLabel(Copy.phoneWaitingBeside(count: waiting.count))
                }
            }
        }
    }
}
