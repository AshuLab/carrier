import CarrierCore
import SwiftUI

/// Back and forward of a window's toolbar, side by side with a hairline between them. It is the toolbar's own buttons, so it keeps their size and
/// glass: the item that holds it draws no glass of its own on top (a group of two buttons draws no line between them, one item with this does).
public struct ToolbarBackForward: View {
    let backName: String
    let forwardName: String
    let canGoBack: Bool
    let canGoForward: Bool
    var backShortcut: KeyboardShortcut?
    var forwardShortcut: KeyboardShortcut?
    let back: () -> Void
    let forward: () -> Void

    public init(
        backName: String,
        forwardName: String,
        canGoBack: Bool,
        canGoForward: Bool,
        backShortcut: KeyboardShortcut? = nil,
        forwardShortcut: KeyboardShortcut? = nil,
        back: @escaping () -> Void,
        forward: @escaping () -> Void
    ) {
        self.backName = backName
        self.forwardName = forwardName
        self.canGoBack = canGoBack
        self.canGoForward = canGoForward
        self.backShortcut = backShortcut
        self.forwardShortcut = forwardShortcut
        self.back = back
        self.forward = forward
    }

    public var body: some View {
        HStack(spacing: Tokens.Space.none) {
            Button(action: back) { Label(backName, systemIcon: .chevronLeft) }
                .disabled(canGoBack == false).keyboardShortcut(backShortcut).help(backName)
            Divider().frame(height: 16)
            Button(action: forward) { Label(forwardName, systemIcon: .chevronRight) }
                .disabled(canGoForward == false).keyboardShortcut(forwardShortcut).help(forwardName)
        }
    }
}
