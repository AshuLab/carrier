import CarrierCore
import SwiftUI

/// What the fold card measures where a pointer and a finger differ: the line and the rows are as tall as the thing that taps them (the iPhone's 44 pt is Apple's smallest target).
enum FoldMetrics {
    #if os(macOS)
    static let line: CGFloat = 30
    static let row: CGFloat = 26
    #elseif os(iOS)
    static let line: CGFloat = 44
    static let row: CGFloat = 44
    #endif
}

extension View {
    /// The Mac's lines are exactly this tall; the iPhone's are at least this tall and grow with the text size, so the largest Dynamic Type does not cut a word.
    func foldHeight(_ height: CGFloat) -> some View {
        #if os(iOS) // iOS only: text that follows Dynamic Type needs room to grow
        padding(.vertical, Tokens.Space.s6).frame(minHeight: height).fixedSize(horizontal: false, vertical: true)
        #else
        frame(height: height)
        #endif
    }
}

extension View {
    /// The size of a card's words: the Mac's own, and on the iPhone three points more, so they sit beside a message (16 pt) and are read at arm's length.
    func foldFont(_ base: CGFloat, weight: Font.Weight? = nil) -> some View {
        #if os(iOS) // iOS only: the card is read beside messages of 16 pt
        scaledFont(base + 3, weight: weight)
        #else
        scaledFont(base, weight: weight)
        #endif
    }

    /// The size of the code a card shows in its rows (a command, a path): as `foldFont`.
    func foldCode(_ base: CGFloat) -> some View {
        #if os(iOS) // iOS only: see `foldFont`
        codeFont(base + 2)
        #else
        codeFont(base)
        #endif
    }
}
