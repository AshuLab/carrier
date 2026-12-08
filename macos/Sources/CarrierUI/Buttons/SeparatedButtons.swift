import CarrierCore
import SwiftUI

/// Buttons side by side with a hairline between each two. The hairline beside the button under the pointer fades out, so that the button's hover fill does not
/// run into the line: it keeps its size and place (nothing moves) and fades in 0.12 s, with no animation under Reduce Motion. Each child view is one segment
/// (a conditional child that is not there is not one, and leaves no line).
/// The pointer is kept in an object that only the hairlines read, so a hover redraws them and not the buttons: a button with a popover is not remade by it.
public struct SeparatedButtons<Content: View>: View {
    let height: CGFloat
    let content: Content
    @State private var pointer = PointerSegment()

    public init(height: CGFloat = 16, @ViewBuilder content: () -> Content) {
        self.height = height
        self.content = content()
    }

    public var body: some View {
        HStack(spacing: Tokens.Space.none) {
            Group(subviews: content) { segments in
                ForEach(Array(segments.enumerated()), id: \.element.id) { index, segment in
                    if index > 0 { Hairline(pointer: pointer, position: index, height: height) }
                    segment.onPointerOver { pointer.over(index, $0) }
                }
            }
        }
    }
}

/// Which segment of a `SeparatedButtons` the pointer is over, nil when none.
@MainActor @Observable final class PointerSegment {
    private(set) var index: Int?

    func over(_ segment: Int, _ inside: Bool) {
        if inside {
            index = segment
        } else if index == segment {
            // leaving a segment after the next one has been entered must not clear the next one
            index = nil
        }
    }

    /// The hairline at `position` (between segment `position - 1` and `position`) is hidden while the pointer is over either of them.
    func hides(_ position: Int) -> Bool { index == position || index == position - 1 }
}

private struct Hairline: View {
    let pointer: PointerSegment
    let position: Int
    let height: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let hidden = pointer.hides(position)
        Divider().frame(height: height)
            .opacity(hidden ? 0 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hidden)
    }
}
