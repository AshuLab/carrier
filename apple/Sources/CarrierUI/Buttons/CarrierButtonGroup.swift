import CarrierCore
import SwiftUI

/// What a group of buttons sits on.
public enum CarrierButtonGroupSurface: CaseIterable {
    /// On the window's header or toolbar.
    case glass
    /// Inside a page or a card.
    case fill
    /// No capsule: inside something that already is one.
    case plain
}

/// Buttons that belong together, on one capsule with a hairline between each two (`SeparatedButtons`). Its buttons are ghost ones of the group's size
/// unless one says otherwise (`.buttonStyle(.carrier(.ghost, size: .toolbar, selected: true))`).
public struct CarrierButtonGroup<Content: View>: View {
    let size: CarrierButtonStyle.Size
    let surface: CarrierButtonGroupSurface
    let corners: CarrierButtonStyle.Corners
    let content: Content

    public init(size: CarrierButtonStyle.Size = .toolbar, surface: CarrierButtonGroupSurface = .glass, corners: CarrierButtonStyle.Corners = .capsule, @ViewBuilder content: () -> Content) {
        self.size = size
        self.surface = surface
        self.corners = corners
        self.content = content()
    }

    public var body: some View {
        let row = SeparatedButtons(height: size.glyph) { content }
            .buttonStyle(CarrierButtonStyle(.ghost, size: size))
            .environment(\.carrierGroup, corners)
            .padding(.horizontal, Tokens.Space.s3)
            .frame(height: size.height)
        let shape = RoundedRectangle(cornerRadius: corners == .capsule ? size.height / 2 : size.radius)
        switch surface {
        case .glass: row.glassSurface(in: shape)
        case .fill: row.background(shape.fill(Color.primary.opacity(0.09)))
        case .plain: row
        }
    }
}

/// Buttons side by side with a hairline between each two. A selected segment (`segmentSelected`) has none beside it, and the hairline beside the button under the pointer fades out, so that the button's hover fill does not
/// run into the line: it keeps its size and place (nothing moves) and fades in 0.12 s, with no animation under Reduce Motion. Each child view is one segment
/// (a conditional child that is not there is not one, and leaves no line).
/// The pointer is kept in an object that only the hairlines read, so a hover redraws them and not the buttons: a button with a popover is not remade by it.
public struct SeparatedButtons<Content: View>: View {
    let height: CGFloat
    let lines: Bool
    let content: Content
    @State private var pointer = PointerSegment()

    public init(height: CGFloat = 16, lines: Bool = true, @ViewBuilder content: () -> Content) {
        self.height = height
        self.lines = lines
        self.content = content()
    }

    public var body: some View {
        HStack(spacing: Tokens.Space.none) {
            Group(subviews: content) { segments in
                ForEach(Array(segments.enumerated()), id: \.element.id) { index, segment in
                    if index > 0, lines { Hairline(pointer: pointer, position: index, height: height) }
                    segment.onPointerOver { pointer.over(index, $0) }
                        .onPreferenceChange(SegmentSelectedKey.self) { pointer.select(index, $0) }
                }
            }
        }
    }
}

private struct SegmentSelectedKey: SwiftUI.PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

extension View {
    /// Tells the `SeparatedButtons` around this segment that what it opens is open, so it draws no hairline beside it.
    public func segmentSelected(_ selected: Bool) -> some View { preference(key: SegmentSelectedKey.self, value: selected) }
}

/// Which segment of a `SeparatedButtons` the pointer is over, nil when none, and which are selected.
@MainActor @Observable final class PointerSegment {
    private(set) var index: Int?
    private(set) var selected: Set<Int> = []

    func select(_ segment: Int, _ on: Bool) {
        if on { selected.insert(segment) } else { selected.remove(segment) }
    }

    func over(_ segment: Int, _ inside: Bool) {
        if inside {
            index = segment
        } else if index == segment {
            // leaving a segment after the next one has been entered must not clear the next one
            index = nil
        }
    }

    /// The hairline at `position` (between segment `position - 1` and `position`) is hidden while either of them is selected or under the pointer.
    func hides(_ position: Int) -> Bool { index == position || index == position - 1 || selected.contains(position) || selected.contains(position - 1) }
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
