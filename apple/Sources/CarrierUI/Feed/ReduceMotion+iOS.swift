#if os(iOS)
import UIKit

/// Whether the person asked for less motion, read where a change is made (a view reads `accessibilityReduceMotion` from the environment).
@MainActor var reduceMotionOn: Bool { UIAccessibility.isReduceMotionEnabled }
#endif
