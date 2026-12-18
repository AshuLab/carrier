#if os(macOS) // macOS only: the Mac's side of the animation, an `NSView` (the iPhone's is the `+iOS` file)
import AppKit
import SwiftUI

/// A light that sweeps over the text it is on, in the primary colour over the secondary one the text has. The light is a layer that Core
/// Animation moves (`Sweep`), masked by the text: nothing in the app ticks it. Still (a hidden window, Reduce Motion) it rests outside the text.
public struct Shimmer: ViewModifier {
    let active: Bool

    public init(active: Bool) { self.active = active }

    public func body(content: Content) -> some View {
        content.overlay {
            if active {
                Sweep(tint: .labelColor, period: 2.2, span: 0.5, from: -0.3, to: 1.3)
                    .mask(content)
            }
        }
    }
}
#endif
