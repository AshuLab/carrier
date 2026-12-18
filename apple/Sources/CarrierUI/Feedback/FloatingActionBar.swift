#if os(macOS)
import CarrierCore
import SwiftUI

/// A capsule of glass that floats at the foot of what it acts on, with what is selected said in words, the actions that can be done to it and a button that lets go of it:
/// the lines selected in a file's text (Copy, Attach to message). The last action is the main one, in the accent.
public struct FloatingActionBar: View {
    public struct Action: Identifiable {
        public let title: String
        /// Before the words, for one whose word is not enough (a removal).
        public let icon: AppIcon?
        public let run: () -> Void
        public var id: String { title }

        public init(_ title: String, icon: AppIcon? = nil, run: @escaping () -> Void) { (self.title, self.icon, self.run) = (title, icon, run) }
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
                // a button keeps its words whole: the title is what gives way
                if action.id == actions.last?.id {
                    Button(action: action.run) { buttonWords(action.title, icon: action.icon, size: 11) }.buttonStyle(CarrierButtonStyle(.primary)).fixedSize()
                } else {
                    Button(action: action.run) { buttonWords(action.title, icon: action.icon, size: 11) }.buttonStyle(CarrierButtonStyle()).fixedSize()
                }
            }
            if let close { IconButton(icon: .close, name: closeName, round: true, action: close) }
        }
        .padding(.leading, Tokens.Space.s14).padding(.trailing, close == nil && actions.isEmpty ? Tokens.Space.s14 : Tokens.Space.s6).padding(.vertical, Tokens.Space.s5).frame(minHeight: 36)
        .glassSurface(in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel(name)
    }
}
#endif
