import CarrierCore
import SwiftUI

extension CodeBlockView.Role {
    public init(_ kind: CodeTokenKind) {
        switch kind {
        case .plain: self = .plain
        case .prompt: self = .prompt
        case .keyword: self = .keyword
        case .string: self = .string
        case .number: self = .number
        case .comment: self = .comment
        case .function: self = .function
        case .type: self = .type
        }
    }

    /// Its colour wherever code is drawn; nil for the text's own.
    var color: Color? { CodeColors.color(self) }
}

/// The colours of the pieces of code: a palette for each look, readable on the block's tint.
enum CodeColors {
    static func color(_ role: CodeBlockView.Role) -> Color? {
        switch role {
        case .plain: nil
        case .prompt: .secondary.opacity(0.7)
        case .keyword: Color(Tokens.Syntax.keyword)
        case .string: Color(Tokens.Syntax.string)
        case .number: Color(Tokens.Syntax.number)
        case .comment: Color(Tokens.Syntax.comment)
        case .function: Color(Tokens.Syntax.function)
        case .type: Color(Tokens.Syntax.type)
        }
    }
}
