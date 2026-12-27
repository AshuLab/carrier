import CarrierCore
import SwiftUI

/// One choice of a short list: its number, its name and a line about it; ⌃1 to ⌃9 choose on the Mac. The rows share `hovered` and are
/// stacked with no space, so the one under the pointer hides the lines beside it.
public struct NumberedOptionRow: View {
    @Environment(\.pieceTheme) private var theme
    let index: Int
    let label: String
    let detail: String?
    let chosen: Bool
    let several: Bool
    let controlDown: Bool
    @Binding var hovered: Int?
    let detailLines: Int?
    let detailOpen: Bool
    let onCut: (Bool) -> Void
    @State private var clampedHeight: CGFloat = 0
    @State private var fullHeight: CGFloat = 0
    let choose: () -> Void

    public init(index: Int, label: String, detail: String?, chosen: Bool, several: Bool = false, controlDown: Bool, hovered: Binding<Int?>, detailLines: Int? = nil, detailOpen: Bool = false, onCut: @escaping (Bool) -> Void = { _ in }, choose: @escaping () -> Void) {
        (self.detailLines, self.detailOpen, self.onCut) = (detailLines, detailOpen, onCut)
        (self.index, self.label, self.detail, self.chosen, self.several, self.controlDown) = (index, label, detail, chosen, several, controlDown)
        _hovered = hovered
        self.choose = choose
    }

    private func detailText(_ detail: String, lines: Int?) -> some View {
        Text(detail).scaledFont(11.5).lineLimit(lines).fixedSize(horizontal: false, vertical: true)
    }

    // the same words cut and whole, unseen at the row's width: whether `detailLines` cuts them, however the row shows them
    private func measures(_ detail: String, lines: Int) -> some View {
        ZStack(alignment: .top) {
            detailText(detail, lines: lines).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { clampedHeight = $0 }
            detailText(detail, lines: nil).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fullHeight = $0 }
        }
        .hidden()
        // a layout pass with no room measures nothing: it must not take back what a real one said
        .onChange(of: clampedHeight > 0 && fullHeight > 0 ? fullHeight > clampedHeight + 0.5 : nil, initial: true) { _, cut in if let cut { onCut(cut) } }
    }

    public var body: some View {
        let line = Button(action: choose) {
            HStack(alignment: .top, spacing: Tokens.Space.s12) {
                ZStack {
                    RoundedRectangle(cornerRadius: several ? Tokens.Radius.small : Tokens.Radius.tile, style: .continuous).fill(chosen ? theme.accent : Color.primary.opacity(0.09))
                    if chosen { Glyph(.check, size: 9, bold: true).foregroundStyle(.white) } else {
                        Text("\(index + 1)").scaledFont(10.5, weight: .semibold, design: .monospaced).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 18, height: 18).padding(.top, Tokens.Space.s1)
                VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                    Text(label).scaledFont(13, weight: .semibold)
                    if let detail, detail.isEmpty == false {
                        detailText(detail, lines: detailOpen ? nil : detailLines).foregroundStyle(.secondary)
                            .background(alignment: .top) { if let detailLines { measures(detail, lines: detailLines) } }
                    }
                }
                Spacer(minLength: 0)
                #if os(macOS)
                if index < 9 {
                    Text("⌃\(index + 1)").scaledFont(11, design: .monospaced).foregroundStyle(.tertiary).opacity(hovered == index || controlDown ? 1 : 0).padding(.top, Tokens.Space.s2)
                }
                #endif
            }
            .padding(.horizontal, Tokens.Space.s10).padding(.vertical, Tokens.Space.s8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fingerTall()
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.tile, style: .continuous).fill(Color.primary.opacity(hovered == index ? 0.07 : 0)))
            .overlay(alignment: .top) {
                if index > 0 { Rectangle().fill(Color.primary.opacity(hovered == index || hovered == index - 1 ? 0 : 0.1)).frame(height: 0.5).padding(.horizontal, Tokens.Space.s10) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(detail.map { "\(label). \($0)" } ?? label)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        #if os(macOS)
        return line.onHover { hovered = $0 ? index : (hovered == index ? nil : hovered) }
            .keyboardShortcut(index < 9 ? KeyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .control) : nil)
        #else
        return line
        #endif
    }
}

public extension View {
    /// Whether ⌃ is down, so the rows show their keys.
    func controlKey(down: Binding<Bool>) -> some View { modifier(ControlKey(down: down)) }
}

private struct ControlKey: ViewModifier {
    @Binding var down: Bool

    func body(content: Content) -> some View {
        #if os(macOS)
        content.onModifierKeysChanged(mask: .control) { _, now in down = now.contains(.control) }
        #else
        content
        #endif
    }
}
