import CarrierCore
import SwiftUI

/// What an answered approval became: one line, with a check when the choice allowed and a cross when it did not.
public struct ApprovalDecidedView: View {
    let text: String
    let allow: Bool

    public init(text: String, allow: Bool) {
        self.text = text
        self.allow = allow
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s6) {
            Glyph(allow ? .check : .close).foregroundStyle(allow ? Color.green : Color.red)
            Text(text).foregroundStyle(.secondary).lineLimit(8).textSelection(.enabled)
        }
        .codeFont(12)
    }
}
