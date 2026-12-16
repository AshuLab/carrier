import CarrierCore
import SwiftUI

/// A capsule of glass that floats at the foot of what it acts on, with what is selected said in words, the actions that can be done to it and a button that lets go of it:
/// the lines selected in a file's text (Copy, Attach to message). The last action is the main one, in the accent.
public struct FloatingActionBar: View {
    public struct Action: Identifiable {
        public let title: String
        public let run: () -> Void
        public var id: String { title }

        public init(_ title: String, run: @escaping () -> Void) { (self.title, self.run) = (title, run) }
    }

    let title: String
    /// What VoiceOver calls the bar.
    let name: String
    let actions: [Action]
    let closeName: String
    let close: (() -> Void)?

    public init(title: String, name: String, actions: [Action], closeName: String = "", close: (() -> Void)? = nil) {
        (self.title, self.name, self.actions, self.closeName, self.close) = (title, name, actions, closeName, close)
    }

    public var body: some View {
        HStack(spacing: Tokens.Space.s6) {
            Text(title).scaledFont(12).monospacedDigit().foregroundStyle(.secondary).lineLimit(1).padding(.trailing, Tokens.Space.s2)
            ForEach(actions) { action in
                if action.id == actions.last?.id {
                    Button(action.title, action: action.run).buttonStyle(CarrierButtonStyle(.primary))
                } else {
                    Button(action.title, action: action.run).buttonStyle(CarrierButtonStyle())
                }
            }
            if let close { IconButton(icon: .close, name: closeName, action: close) }
        }
        .padding(.leading, Tokens.Space.s14).padding(.trailing, close == nil && actions.isEmpty ? Tokens.Space.s14 : Tokens.Space.s6).padding(.vertical, Tokens.Space.s5).frame(minHeight: 36)
        .glassSurface(in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel(name)
    }
}
