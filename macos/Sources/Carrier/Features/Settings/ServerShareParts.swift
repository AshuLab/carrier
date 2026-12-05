import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// A Copy button of the Server page that puts `text` on the pasteboard and says Copied for a moment. `text` is a closure so a secret (the token) is read only when it is pressed.
struct ShareCopyButton: View {
    let text: () -> String?
    @State private var copied = false

    var body: some View {
        Button { copy() } label: { Text(copied ? Copy.serverShareCopied() : Copy.serverShareCopy()) }
            .buttonStyle(SecondaryCapsuleButtonStyle())
    }

    private func copy() {
        guard let text = text() else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }
}

/// A value in small type that can be selected, with its Copy button.
struct ShareValueWithCopy: View {
    let value: String
    let mono: Bool

    var body: some View {
        HStack(spacing: Tokens.Space.s8) {
            Text(value).scaledFont(12, design: mono ? .monospaced : .default).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
            ShareCopyButton { value }
        }
    }
}
