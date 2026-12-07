import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Shared resize handle for split panes and the bottom terminal drawer: nothing is drawn, the gap it fills is the hit area, with the resize cursor and accessibility adjustment.
struct TerminalResizeHandle: View {
    let horizontal: Bool
    /// The room the handle takes: the gap between two panes, or the gap above the drawer.
    let thickness: CGFloat
    let accessibilityLabel: String
    let accessibilityValue: String
    let onDragChanged: (CGFloat) -> Void
    let onDragEnded: () -> Void
    let onAdjust: (Bool) -> Void

    var body: some View {
        Color.clear
            .frame(width: horizontal ? thickness : nil, height: horizontal ? nil : thickness)
            .frame(maxWidth: horizontal ? nil : .infinity, maxHeight: horizontal ? .infinity : nil)
            .contentShape(Rectangle())
            .hoverCursor(horizontal ? .resizeLeftRight : .resizeUpDown)
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { value in
                        let delta = horizontal ? value.translation.width : value.translation.height
                        onDragChanged(delta)
                    }
                    .onEnded { _ in
                        onDragEnded()
                    }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityLabel)
            .accessibilityValue(accessibilityValue)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: onAdjust(true)
                case .decrement: onAdjust(false)
                @unknown default: break
                }
            }
    }
}

/// Pushes `cursor` onto AppKit's cursor stack while hovered and always pops it cleanly on hover exit or disappear.
private struct HoverCursorModifier: ViewModifier {
    let cursor: NSCursor
    var onHoverChange: ((Bool) -> Void)? = nil
    @State private var pushed = false

    func body(content: Content) -> some View {
        content
            .onHover { inside in
                onHoverChange?(inside)
                if inside && pushed == false {
                    cursor.push()
                    pushed = true
                } else if inside == false && pushed {
                    NSCursor.pop()
                    pushed = false
                }
            }
            .onDisappear {
                if pushed {
                    NSCursor.pop()
                    pushed = false
                }
            }
    }
}

extension View {
    func hoverCursor(_ cursor: NSCursor, onHoverChange: ((Bool) -> Void)? = nil) -> some View {
        modifier(HoverCursorModifier(cursor: cursor, onHoverChange: onHoverChange))
    }
}
