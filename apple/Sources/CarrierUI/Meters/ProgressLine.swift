import CarrierCore
import SwiftUI

/// How far something that downloads or loads is: the system's bar with its words after it. It takes the width it is given.
public struct ProgressLine: View {
    let part: Double
    let words: String

    /// `part` goes from 0 to 1.
    public init(_ part: Double, _ words: String) { (self.part, self.words) = (part, words) }

    public var body: some View {
        HStack(spacing: Tokens.Space.s6) {
            ProgressView(value: part).animation(.linear(duration: 0.2), value: part)
            Text(words).scaledFont(11).foregroundStyle(.secondary).monospacedDigit().fixedSize()
        }
        .accessibilityElement(children: .combine)
    }
}
