import CarrierCore
import SwiftUI

public struct ComposerChip<Mark: View>: View {
    let words: [String]
    let account: String?
    let prominent: Bool
    let collapsed: Bool
    let mark: Mark

    public init(_ words: [String], account: String? = nil, prominent: Bool = false, collapsed: Bool = false, @ViewBuilder mark: () -> Mark) {
        self.words = words
        self.account = account
        self.prominent = prominent
        self.collapsed = collapsed
        self.mark = mark()
    }

    public var body: some View {
        #if os(macOS)
        HStack(spacing: Tokens.Space.s8) {
            mark
            HStack(spacing: Tokens.Space.s5) {
                if let account {
                    Text(account).fontWeight(.semibold).lineLimit(1)
                    Text("·").foregroundStyle(.secondary)
                }
                Text(words.first ?? "…").fontWeight(.medium).lineLimit(1)
                ForEach(words.dropFirst(), id: \.self) { word in
                    Text("·").foregroundStyle(.secondary)
                    Text(word).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Glyph(.chevronDown, size: 9).foregroundStyle(.secondary)
        }
        .font(.callout).padding(.horizontal, Tokens.Space.s12).frame(height: 34)
        .glassSurface(.regular.interactive(), flat: Color.primary.opacity(0.08), in: Capsule())
        .contentShape(Capsule())
        #else
        if collapsed {
            mark
                .frame(width: 34, height: 34)
                .background(Circle().fill(Color.primary.opacity(0.08)))
                .frame(width: 44, height: 44).contentShape(Circle())
        } else {
            HStack(spacing: Tokens.Space.s5) {
                mark
                Text(words.isEmpty ? "…" : words.joined(separator: " · ")).lineLimit(1).truncationMode(prominent ? .tail : .middle)
                Glyph(.chevronDown, size: 9).foregroundStyle(.tertiary)
            }
            .scaledFont(13, weight: prominent ? .semibold : .medium)
            .padding(.horizontal, Tokens.Space.s10).frame(height: prominent ? 34 : 32)
            .background(Capsule().fill(Color.primary.opacity(0.08)))
            .padding(.vertical, prominent ? Tokens.Space.s5 : Tokens.Space.s6).contentShape(Capsule())
        }
        #endif
    }
}
