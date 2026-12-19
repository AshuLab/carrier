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
        padding(.vertical, Tokens.Space.s6).frame(minHeight: height)
        #else
        frame(height: height)
        #endif
    }
}
