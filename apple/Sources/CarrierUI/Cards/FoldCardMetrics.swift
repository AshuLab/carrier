import SwiftUI

/// What the fold card measures where a pointer and a finger differ: the line and the rows are as tall as the thing that taps them (the iPhone's 44 pt is Apple's smallest target).
enum FoldMetrics {
    #if os(macOS)
    static let line: CGFloat = 30
    static let row: CGFloat = 26
    #elseif os(iOS)
    static let line: CGFloat = 44
    static let row: CGFloat = 40
    #endif
}
