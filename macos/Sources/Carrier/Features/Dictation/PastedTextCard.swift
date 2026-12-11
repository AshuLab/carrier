import CarrierCore
import CarrierUI
import SwiftUI

/// A long text pasted into a message that was sent, as a card of glass in the family of the attached files: a badge, "Pasted text" over what it holds (its
/// characters, lines and tokens) and Expand to read it where it is (a scroll of at most 220 points). It stands where the text was pasted, between the words
/// before and after it. In the box the same card is `PasteCell`, which opens in a popover to be edited.
struct PastedTextCard: View {
    let text: String
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let summary = PasteSummary(text)
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            HStack(spacing: Tokens.Space.s10) {
                Glyph(.fileText, size: 15, bold: true).foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(Color(Tokens.Attachment.log))
                    .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.tile))
                    .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.tile).strokeBorder(.white.opacity(0.16), lineWidth: 0.5))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Tokens.Space.none) {
                    Text(Copy.dictationPastedText()).scaledFont(12.5, weight: .semibold).lineLimit(1)
                    Text(summary.stats).scaledFont(11).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 12)
                Button { toggle() } label: { Text(open ? Copy.dictationCollapse() : Copy.dictationExpand()) }
                    .buttonStyle(HoverTextButtonStyle(tint: nil))
            }
            .padding(.leading, Tokens.Space.s5).padding(.trailing, Tokens.Space.s8).padding(.vertical, Tokens.Space.s5)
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
        .accessibilityElement(children: .contain)
    }

    private func toggle() {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.22)) { open.toggle() }
    }
}
