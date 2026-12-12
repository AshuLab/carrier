import AppKit
import CarrierCore
import SwiftUI

/// A project's icon: its image, or its mark or initials in white on its color, in a rounded square of glass tinted with it. A bright arc goes
/// round its edge while an agent works (`WorkingRing`). In a sidebar row it is neutral until the row is selected or hovered (`rowActive`).
public struct ProjectIcon: View {
    /// The letters inside the tile, when it has no mark.
    let initials: String
    let color: Color
    var mark: AppIcon? = nil
    var image: NSImage? = nil
    var working = false
    /// The ring is the cyan of a session that waits for something it started, not the violet of one that works.
    var background = false
    /// The ring goes once round in green, fast, after `working`: the agent just ended its turn. The owner takes it away a moment later.
    var finished = false
    /// The side of the tile: the list's 32 by default, a project's own page draws it larger. The corner, the mark and the letters grow with it.
    var side: CGFloat = ProjectIcon.size

    public init(
        initials: String,
        color: Color,
        mark: AppIcon? = nil,
        image: NSImage? = nil,
        working: Bool = false,
        background: Bool = false,
        finished: Bool = false,
        side: CGFloat = ProjectIcon.size
    ) {
        self.initials = initials
        self.color = color
        self.mark = mark
        self.image = image
        self.working = working
        self.background = background
        self.finished = finished
        self.side = side
    }
    @Environment(\.rowActive) private var active
    public static let size: CGFloat = 32
    /// The side of the icon at the head of a project's page.
    public static let heroSize: CGFloat = 72
    public static let radius: CGFloat = Tokens.Radius.tile
    /// 24 muted colours: 12 hues, each in a fuller and a greyer tone, the brightness of each chosen so the white letters keep at least 4.5:1.
    public static let palette: [Color] = [
        Tokens.ProjectIcon.p01, Tokens.ProjectIcon.p02, Tokens.ProjectIcon.p03, Tokens.ProjectIcon.p04, Tokens.ProjectIcon.p05, Tokens.ProjectIcon.p06,
        Tokens.ProjectIcon.p07, Tokens.ProjectIcon.p08, Tokens.ProjectIcon.p09, Tokens.ProjectIcon.p10, Tokens.ProjectIcon.p11, Tokens.ProjectIcon.p12,
        Tokens.ProjectIcon.p13, Tokens.ProjectIcon.p14, Tokens.ProjectIcon.p15, Tokens.ProjectIcon.p16, Tokens.ProjectIcon.p17, Tokens.ProjectIcon.p18,
        Tokens.ProjectIcon.p19, Tokens.ProjectIcon.p20, Tokens.ProjectIcon.p21, Tokens.ProjectIcon.p22, Tokens.ProjectIcon.p23, Tokens.ProjectIcon.p24,
    ].map { Color($0) }

    /// How much larger than the list's tile this one is.
    private var scale: CGFloat { side / Self.size }
    private var radius: CGFloat { Self.radius * scale }

    public var body: some View {
        Group {
            if let image {
                Color.clear
                    .frame(width: side, height: side)
                    .glassSurface(in: .rect(cornerRadius: radius))
                    .overlay {
                        Image(nsImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: side, height: side)
                            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                            .saturation(active ? 1 : 0)
                            .opacity(active ? 1 : 0.72)
                    }
            } else {
                Color.clear
                    .frame(width: side, height: side)
                    .glassSurface(active ? .regular.tint(color) : .regular, flat: active ? color : Color.primary.opacity(0.07), in: .rect(cornerRadius: radius))
                    .overlay {
                        if let mark {
                            Glyph(mark, size: 15 * scale, bold: true).foregroundStyle(active ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                        } else {
                            Text(initials).scaledFont((initials.count > 2 ? 10.5 : 12) * scale, weight: .semibold).tracking(initials.count > 2 ? 0 : 0.3)
                                .foregroundStyle(active ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                        }
                    }
            }
        }
        .animation(.easeOut(duration: 0.15), value: active)
        .overlay { if working || finished { WorkingRing(finished: finished && working == false, background: background).transition(.opacity) } }
        .animation(.easeOut(duration: 0.3), value: finished)
    }
}
