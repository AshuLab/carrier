import SwiftUI

/// Tailscale's mark, nine dots in three rows, drawn here so no image of theirs is bundled; `dimmed` is the mark of a Tailscale that is not in use.
public struct TailscaleMark: View {
    var dimmed: Bool
    var color: Color

    public init(dimmed: Bool = false, color: Color = .primary) {
        (self.dimmed, self.color) = (dimmed, color)
    }

    public var body: some View {
        Canvas { context, size in
            let step = size.width / 3
            let radius = step * 0.36
            for row in 0..<3 {
                for column in 0..<3 {
                    let bright = row == 1 || (row == 2 && column == 1)
                    let center = CGPoint(x: step * (CGFloat(column) + 0.5), y: step * (CGFloat(row) + 0.5))
                    let dot = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
                    context.fill(dot, with: .color(color.opacity(dimmed ? 0.25 : (bright ? 1 : 0.3))))
                }
            }
        }
        .frame(width: 20, height: 20).accessibilityHidden(true)
    }
}
