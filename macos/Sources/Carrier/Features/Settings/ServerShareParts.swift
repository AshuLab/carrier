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

/// A small ⓘ whose tooltip holds the longer word about a row or a group, so the page keeps one short line each and the rest is one pointer away. It is not a button: it only says.
struct InfoTip: View {
    let text: String

    var body: some View {
        Glyph(.info, size: 12).foregroundStyle(.secondary).frame(width: 18, height: 18).tooltip(text).accessibilityLabel(text)
    }
}

/// Tailscale's mark, nine dots in three rows, drawn here so no image of theirs is bundled; `dimmed` is the mark of a Tailscale that is not in use.
struct TailscaleMark: View {
    var dimmed = false

    var body: some View {
        Canvas { context, size in
            let step = size.width / 3
            let radius = step * 0.36
            for row in 0..<3 {
                for column in 0..<3 {
                    let bright = row == 1 || (row == 2 && column == 1)
                    let center = CGPoint(x: step * (CGFloat(column) + 0.5), y: step * (CGFloat(row) + 0.5))
                    let dot = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
                    context.fill(dot, with: .color(.primary.opacity(dimmed ? 0.25 : (bright ? 1 : 0.3))))
                }
            }
        }
        .frame(width: 20, height: 20).accessibilityHidden(true)
    }
}

/// The tile of a row of the Server page that has a mark of its own (Tailscale's), with a dot at the corner that says how it stands when it is known.
struct ShareTile<Mark: View>: View {
    let tone: ServerTone?
    @ViewBuilder var mark: Mark

    var body: some View {
        mark.frame(width: 38, height: 38).background(RoundedRectangle(cornerRadius: Tokens.Radius.tile, style: .continuous).fill(Color.primary.opacity(0.08)))
            .overlay(alignment: .bottomTrailing) {
                if let tone { Circle().fill(tone.color).frame(width: 9, height: 9).offset(x: Tokens.Space.s3, y: Tokens.Space.s3) }
            }
            .accessibilityHidden(true)
    }
}
