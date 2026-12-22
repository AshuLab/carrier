import CarrierCore
import SwiftUI

public struct PastedTextCard: View {
    public nonisolated static let height: CGFloat = 44
    public nonisolated static let widest: CGFloat = 440
    public nonisolated static let tile: CGFloat = 32
    public nonisolated static let tileInset = CGFloat(Tokens.Space.s5)

    private let text: String
    private let kept: Binding<Bool>?
    @State private var own = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(text: String, open: Binding<Bool>? = nil) {
        self.text = text
        kept = open
    }

    private var open: Bool { kept?.wrappedValue ?? own }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            Button(action: toggle) {
                HStack(spacing: Tokens.Space.s10) {
                    AttachmentBadge(Color(Tokens.Attachment.log)) { Glyph(.fileText, size: 15, bold: true).foregroundStyle(.white) }
                    VStack(alignment: .leading, spacing: Tokens.Space.none) {
                        Text(Copy.dictationPastedText()).scaledFont(12.5, weight: .semibold).lineLimit(1)
                        Text(PasteSummary(text).stats).scaledFont(11).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: Tokens.Space.s12)
                    Text(open ? Copy.dictationCollapse() : Copy.dictationExpand()).scaledFont(12).foregroundStyle(.secondary)
                }
                .padding(.leading, Self.tileInset).padding(.trailing, Tokens.Space.s8).padding(.vertical, Tokens.Space.s5)
                .frame(minHeight: Self.height)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(open ? Copy.pieceExpanded() : Copy.pieceCollapsed())
            if open {
                ScrollView {
                    Text(text).scaledFont(11.5, design: .monospaced).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(Tokens.Space.s10)
                }
                .frame(maxHeight: 220)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.tile).fill(Color.primary.opacity(0.06)))
                .padding(.horizontal, Tokens.Space.s6).padding(.bottom, Tokens.Space.s6)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
            }
        }
        .glassSurface(in: RoundedRectangle(cornerRadius: Tokens.Radius.card))
        .frame(maxWidth: Self.widest)
        .accessibilityElement(children: .contain)
    }

    private func toggle() {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.22)) {
            if let kept { kept.wrappedValue.toggle() } else { own.toggle() }
        }
    }
}
