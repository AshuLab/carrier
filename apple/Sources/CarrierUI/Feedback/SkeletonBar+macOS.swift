#if os(macOS) // macOS only: the Mac's side of the animation, an `NSView` (the iPhone's is the `+iOS` file)
import AppKit
import CarrierCore
import SwiftUI

/// A bar of a skeleton: the grey a line of text or a tile will fill, with a light that sweeps over it while something loads. With Reduce Motion on it is still.
public struct SkeletonBar: View {
    let width: CGFloat?
    let height: CGFloat
    var radius: CGFloat = 5
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(width: CGFloat? = nil, height: CGFloat, radius: CGFloat = 5) { self.width = width; self.height = height; self.radius = radius }

    public var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Color.secondary.opacity(0.16))
            .overlay {
                if reduceMotion == false {
                    Sweep(tint: NSColor.labelColor.withAlphaComponent(0.12), period: 1.6, span: 0.6, from: -0.4, to: 1.4)
                        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                }
            }
            .frame(width: width, height: height)
            .accessibilityHidden(true)
    }
}
#endif
