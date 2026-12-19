import CarrierCore
import SwiftUI

/// A project's icon: an `Avatar` of glass tinted with its color, with its image, or its mark or initials in white on it. A bright arc goes
/// round its edge while an agent works (`WorkingRing`). In a sidebar row it is neutral until the row is selected or hovered (`rowActive`).
public struct ProjectIcon: View {
    /// The letters inside the tile, when it has no mark.
    let initials: String
    let color: Color
    var mark: AppIcon? = nil
    var image: PlatformImage? = nil
    var working = false
    /// The ring is the cyan of a session that waits for something it started, not the violet of one that works.
    var background = false
    /// The ring goes once round in green, fast, after `working`: the agent just ended its turn. The owner takes it away a moment later.
    var finished = false
    /// A scratch session's tile (ADR 0105): no project, so no colour, picture or letters of its own; its mark is `scratchMark`.
    var scratch = false
    /// The side of the tile: the list's 32 by default, a project's own page draws it larger. The corner, the mark and the letters grow with it.
    var side: CGFloat = ProjectIcon.size
    /// A plain fill of the color and not glass: the tile of a row that scrolls in a long list, where glass is for the controls.
    var solid = false

    public init(
        initials: String,
        color: Color,
        mark: AppIcon? = nil,
        image: PlatformImage? = nil,
        working: Bool = false,
        background: Bool = false,
        finished: Bool = false,
        scratch: Bool = false,
        side: CGFloat = ProjectIcon.size,
        solid: Bool = false
    ) {
        self.initials = scratch ? "" : initials
        self.color = color
        self.mark = scratch ? Self.scratchMark : mark
        self.image = scratch ? nil : image
        self.scratch = scratch
        self.working = working
        self.background = background
        self.finished = finished
        self.side = side
        self.solid = solid
    }
    @Environment(\.rowActive) private var active
    public static let size: CGFloat = 32
    /// The side of the icon at the head of a project's page.
    public static let heroSize: CGFloat = 72
    public static let radius: CGFloat = Tokens.Radius.tile
    /// The glyph in a scratch session's tile.
    public static let scratchMark = AppIcon.pencil
    /// The grey a scratch tile wears when active, in place of a project's colour: the muted grey of the palette's hues, with white on it at 4.5:1 or more.
    public static let scratchColor = Color(Tokens.ProjectColor.gray)
    /// 24 muted colours: 12 hues, each in a fuller and a greyer tone, the brightness of each chosen so the white letters keep at least 4.5:1.
    public static let palette: [Color] = [
        Tokens.ProjectIcon.p01, Tokens.ProjectIcon.p02, Tokens.ProjectIcon.p03, Tokens.ProjectIcon.p04, Tokens.ProjectIcon.p05, Tokens.ProjectIcon.p06,
        Tokens.ProjectIcon.p07, Tokens.ProjectIcon.p08, Tokens.ProjectIcon.p09, Tokens.ProjectIcon.p10, Tokens.ProjectIcon.p11, Tokens.ProjectIcon.p12,
        Tokens.ProjectIcon.p13, Tokens.ProjectIcon.p14, Tokens.ProjectIcon.p15, Tokens.ProjectIcon.p16, Tokens.ProjectIcon.p17, Tokens.ProjectIcon.p18,
        Tokens.ProjectIcon.p19, Tokens.ProjectIcon.p20, Tokens.ProjectIcon.p21, Tokens.ProjectIcon.p22, Tokens.ProjectIcon.p23, Tokens.ProjectIcon.p24,
    ].map { Color($0) }

    /// How much larger than the list's tile this one is.
    private var scale: CGFloat { side / Self.size }

    public var body: some View {
        // glass tinted with the colour while the row is active, clear glass (a quiet fill with Glass off) while it is not
        Avatar(size: AvatarSize(side), shape: .tile, fill: Self.fill(color, scratch: scratch, hasImage: image != nil, active: active, solid: solid)) { _ in face }
            .overlay { if scratch { outline } }
            .animation(.easeOut(duration: 0.15), value: active)
            .overlay { if working || finished { WorkingRing(finished: finished && working == false, background: background).transition(.opacity) } }
            .animation(.easeOut(duration: 0.3), value: finished)
    }

    /// Whether the tile wears its color: its row is active, or it is a plain fill that always does.
    private var lit: Bool { active || solid }

    /// The avatar's fill: glass tinted by `tint`, or a plain fill when `solid`; a scratch tile never gets the project's `color`.
    static func fill(_ color: Color, scratch: Bool, hasImage: Bool, active: Bool, solid: Bool = false) -> AvatarFill {
        solid ? .color(scratch ? scratchColor : color) : .glass(tint(color, scratch: scratch, hasImage: hasImage, active: active))
    }

    /// The colour the glass is tinted with: the project's while the row is active and the tile has no picture; a scratch tile's is the neutral grey, whatever
    /// `color` says, and none at rest.
    static func tint(_ color: Color, scratch: Bool, hasImage: Bool, active: Bool) -> Color? {
        if scratch { return active ? scratchColor : nil }
        return hasImage == false && active ? color : nil
    }

    /// The dashed edge of a scratch tile, drawn here in plain SwiftUI because the iPhone's SVG renderer does not read dashes (`EmptyStateView` draws its card the same way).
    private var outline: some View {
        AvatarFrame(shape: .tile, side: side)
            .strokeBorder(lit ? Color.white.opacity(0.55) : Color.secondary.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
            .allowsHitTesting(false)
    }

    /// The picture, or the mark, or the letters; neutral until the row is active.
    @ViewBuilder private var face: some View {
        if let image {
            Image(platform: image).resizable().scaledToFill().frame(width: side, height: side).saturation(lit ? 1 : 0).opacity(lit ? 1 : 0.72)
        } else if let mark {
            Glyph(mark, size: 15 * scale, bold: true).foregroundStyle(lit ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
        } else {
            Text(initials).scaledFont((initials.count > 2 ? 10.5 : 12) * scale, weight: .semibold).tracking(initials.count > 2 ? 0 : 0.3)
                .foregroundStyle(lit ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
        }
    }
}
