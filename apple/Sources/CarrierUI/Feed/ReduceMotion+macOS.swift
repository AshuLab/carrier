#if os(macOS) // macOS only: the Mac's side of the Reduce Motion setting, `NSWorkspace` (the iPhone's is the `+iOS` file)
import AppKit

/// Whether the person asked for less motion, read where a change is made (a view reads `accessibilityReduceMotion` from the environment).
@MainActor var reduceMotionOn: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
#endif
