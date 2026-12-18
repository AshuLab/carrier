#if os(macOS)
import AppKit
import CarrierCore
import SwiftUI

/// The outline of an avatar.
public enum AvatarShape: Sendable {
    /// A rounded square, the corner a fixed part of the side so every size has the same shape.
    case tile
    case circle
}

/// The scale: the sides the app draws an identity at. A mark inside takes `markRatio` of the side.
public struct AvatarSize: Equatable, Sendable {
    public let points: CGFloat
    public init(_ points: CGFloat) { self.points = points }
    /// A row's second line, the pieces of a sidebar row.
    public static let xs = AvatarSize(14)
    /// Beside a line of a list or a chart.
    public static let sm = AvatarSize(22)
    /// A project's tile in a list.
    public static let md = AvatarSize(32)
    /// The tile at the left of a row of Settings.
    public static let lg = AvatarSize(38)
    /// The icon at the head of a page.
    public static let xl = AvatarSize(72)
    /// How much of the side a mark in the face takes: 58 %, and 75 % on the smallest, where less would be too small to tell.
    var markRatio: CGFloat { points <= 16 ? 0.75 : 0.58 }
    /// A tile's corner as a part of its side: the app's tile radius (10) at the project tile's 32, so the working ring drawn at that radius follows the edge.
    public static let tileCorner: CGFloat = Tokens.Radius.tile / 32
}

public enum AvatarFill {
    /// A quiet grey, for a mark in the text colour (a provider's, an account's).
    case neutral
    /// A colour with white in it: its letters or mark are white, so the colour keeps 4.5:1 with white (`ProjectIcon.palette` does).
    case color(Color)
    /// No fill: only the shape, for a face that is a picture of its own (a file's icon).
    case clear
    /// A colour of the app's tones (`BadgeTone`): its soft fill and its word, kept at 4.5:1, so a mark in the tone reads in light and dark and over any accent.
    case tone(BadgeTone)
    /// A colour at `opacity` under a face that has its own colours (a terminal's icon in the colour the person gave it).
    case soft(Color, opacity: Double = 0.2)
    /// The app's glass (`glassSurface`: flat under Settings > Appearance > Glass off), clear or tinted with a colour; a tinted one has white in it, as `.color` does.
    case glass(Color? = nil)
}

/// Who or what a thing is, as a small picture: a project, a bot, an account, a provider, a server. The one frame of every such picture: a size from the scale,
/// a shape (a rounded square, `.tile`, as the app draws them, or a `.circle`), a fill, the face in it and, in a corner, a badge. What is inside is a mark, a few
/// letters or a photo; `Avatar(initials:color:image:mark:)` takes the three and shows the first it has (the photo, else the mark, else the letters), so a photo
/// that has not arrived or failed leaves the letters, as a fallback does.
public struct Avatar<Content: View>: View {
    let size: AvatarSize
    let shape: AvatarShape
    let fill: AvatarFill
    let badge: AvatarBadge?
    let content: Content

    /// - Parameter content: the face, given the side a mark in it is drawn at.
    public init(size: AvatarSize = .md, shape: AvatarShape = .tile, fill: AvatarFill = .neutral, badge: AvatarBadge? = nil, @ViewBuilder content: (CGFloat) -> Content) {
        self.size = size
        self.shape = shape
        self.fill = fill
        self.badge = badge
        self.content = content(size.points * size.markRatio)
    }

    @Environment(\.colorScheme) private var scheme
    @Environment(\.pieceTheme) private var theme

    public var body: some View {
        surface
            .clipShape(frame)
            .overlay(alignment: .topLeading) { badge?.make(size.points, shape) }
    }

    @ViewBuilder private var surface: some View {
        let sized = face.frame(width: size.points, height: size.points)
        switch fill {
        case .neutral: sized.background(frame.fill(Color.primary.opacity(0.07)))
        case .clear: sized
        case .soft(let color, let opacity): sized.background(frame.fill(color.opacity(opacity)))
        case .tone(let tone): sized.background(frame.fill(Color(toneLook(tone).fill))).foregroundStyle(Color(toneLook(tone).ink))
        case .color(let color): sized.background(frame.fill(color))
        case .glass(let tint):
            sized.glassSurface(tint.map { Glass.regular.tint($0) } ?? .regular, flat: tint ?? Color.primary.opacity(0.07), in: frame)
        }
    }

    private func toneLook(_ tone: BadgeTone) -> SoftPill {
        let scheme: ThemeScheme = scheme == .dark ? .dark : .light
        return tone.look(scheme, accent: theme.accentRGBA(scheme))
    }

    @ViewBuilder private var face: some View {
        switch fill {
        case .neutral, .clear, .soft, .tone, .glass(nil): content
        case .color, .glass: content.foregroundStyle(.white)
        }
    }

    private var frame: AvatarFrame { AvatarFrame(shape: shape, side: size.points) }
}

/// The outline of an avatar of `side`.
struct AvatarFrame: InsettableShape {
    let shape: AvatarShape
    let side: CGFloat
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let rect = rect.insetBy(dx: inset, dy: inset)
        switch shape {
        case .tile: return RoundedRectangle(cornerRadius: side * AvatarSize.tileCorner, style: .continuous).path(in: rect)
        case .circle: return Circle().path(in: rect)
        }
    }

    func inset(by amount: CGFloat) -> AvatarFrame { var copy = self; copy.inset += amount; return copy }
}

/// What the face of an avatar is when it is a picture, a mark or letters: the first it has.
public struct AvatarFace: View {
    let initials: String
    let image: NSImage?
    let mark: AppIcon?
    let side: CGFloat
    /// The side of the whole avatar, for a photo that fills it.
    let full: CGFloat

    public var body: some View {
        ZStack {
            if let mark {
                Glyph(mark, size: side * 0.8, bold: true)
            } else {
                Text(initials).scaledFont(side * (initials.count > 2 ? 0.6 : 0.655), weight: .semibold).tracking(initials.count > 2 ? 0 : 0.3).lineLimit(1)
            }
            if let image { Image(nsImage: image).resizable().scaledToFill().frame(width: full, height: full) }
        }
    }
}

extension Avatar where Content == AvatarFace {
    /// A coloured avatar: the photo if there is one, else the mark, else the letters (white, on `color`).
    public init(initials: String, color: Color, image: NSImage? = nil, mark: AppIcon? = nil, size: AvatarSize = .md, shape: AvatarShape = .tile, badge: AvatarBadge? = nil) {
        self.init(size: size, shape: shape, fill: .color(color), badge: badge) { side in AvatarFace(initials: initials, image: image, mark: mark, side: side, full: size.points) }
    }
}

/// What sits at the corner of an avatar: a state's dot, or a smaller picture (the account a role runs on) in a disc. It is centred on the edge of the shape at
/// 45° below and to the right, which is the corner of a tile's rounded corner and a point of a circle's rim, never the empty corner of a circle's box.
public struct AvatarBadge {
    let make: (CGFloat, AvatarShape) -> AnyView

    /// Where the badge's centre is, as a fraction of the side from the top left.
    private static func centre(_ shape: AvatarShape) -> CGFloat {
        switch shape {
        case .tile: 0.9
        case .circle: 0.5 + 0.5 * 0.7071
        }
    }

    private static func place(_ diameter: CGFloat, side: CGFloat, shape: AvatarShape) -> CGFloat { centre(shape) * side - diameter / 2 }

    /// A dot of `color`, a quarter of the avatar.
    public static func dot(_ color: Color) -> AvatarBadge {
        AvatarBadge { side, shape in
            let diameter = max(8, side * 0.26), at = place(diameter, side: side, shape: shape)
            return AnyView(Circle().fill(color).frame(width: diameter, height: diameter).offset(x: at, y: at))
        }
    }

    /// Any view of its own `side`, centred where the others are, for a corner mark that is not a dot or a disc.
    public static func view<Mark: View>(side: CGFloat, @ViewBuilder _ content: @escaping () -> Mark) -> AvatarBadge {
        AvatarBadge { avatarSide, shape in
            let at = place(side, side: avatarSide, shape: shape)
            return AnyView(content().frame(width: side, height: side).offset(x: at, y: at))
        }
    }

    /// A disc (`avatarCornerDisc`) with `content` in it, given the side of the mark that fits.
    public static func disc<Mark: View>(@ViewBuilder _ content: @escaping (CGFloat) -> Mark) -> AvatarBadge {
        AvatarBadge { side, shape in
            let diameter = max(14, side * 0.42), at = place(diameter, side: side, shape: shape)
            return AnyView(content(diameter * 0.58).frame(width: diameter, height: diameter).avatarCornerDisc().offset(x: at, y: at))
        }
    }
}

/// Several avatars side by side, overlapping, with the ones that do not fit as "+n" in one more of the same size and shape. Each hides the part of itself the next
/// one covers, so the overlap shows the background and not a ring of a colour the background may not be (a selected row, another theme).
/// Under the pointer (`expandsOnHover`) the avatars spread apart and the hidden ones come in, so every one can be seen, and they close again when it leaves.
/// It reads as one thing: `label` says who is in it.
public struct AvatarGroup<Data: RandomAccessCollection, ID: Hashable, Item: View>: View {
    let data: Data
    let id: KeyPath<Data.Element, ID>
    let max: Int
    let size: AvatarSize
    let shape: AvatarShape
    let label: String
    let fill: AvatarFill
    let expandsOnHover: Bool
    let item: (Data.Element) -> Item

    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        _ data: Data, id: KeyPath<Data.Element, ID>, max: Int = 3, size: AvatarSize = .sm, shape: AvatarShape = .tile, label: String, fill: AvatarFill = .neutral, expandsOnHover: Bool = true,
        @ViewBuilder item: @escaping (Data.Element) -> Item
    ) {
        self.data = data
        self.id = id
        self.max = max
        self.size = size
        self.shape = shape
        self.label = label
        self.fill = fill
        self.expandsOnHover = expandsOnHover
        self.item = item
    }

    /// How much of one avatar the next covers: a quarter, and less on the smallest, which a quarter would leave a sliver of.
    private var overlap: CGFloat { size.points * (size.points >= 20 ? 0.28 : 0.15) }
    /// The gap the cut leaves around the avatar on top.
    private static var gap: CGFloat { 1.5 }
    private var open: Bool { hovering && expandsOnHover }

    public var body: some View {
        let layout = open ? AvatarGroupLayout(count: data.count, max: data.count) : AvatarGroupLayout(count: data.count, max: max)
        let shown = Array(data.prefix(layout.shown))
        // negative while it is open: the avatars are apart, and the cut each one makes lies beyond its edge
        let covered = open ? -Tokens.Space.s3 : overlap
        // the avatars stay laid out as folded and each is moved apart by an offset of its own, which is what lets each spring a little after the one before it
        // (a hand of cards opening); the room the group takes, which what sits beside it follows, grows smoothly in the hover's own transaction, without the bounce
        let travel = overlap + Tokens.Space.s3
        let spread = CGFloat(shown.count + (layout.hidden > 0 ? 1 : 0) - 1) * travel
        let spring = Animation.spring(duration: 0.34, bounce: 0.3)
        HStack(spacing: -overlap) {
            ForEach(shown, id: id) { element in
                let position = shown.firstIndex { $0[keyPath: id] == element[keyPath: id] } ?? 0
                item(element)
                    .modifier(CutForNext(active: position < shown.count - 1 || layout.hidden > 0, side: size.points, overlap: covered, gap: Self.gap, shape: shape))
                    .offset(x: open ? CGFloat(position) * travel : 0)
                    .animation(reduceMotion ? nil : spring.delay(Double(position) * 0.02), value: open)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
            if layout.hidden > 0 {
                Avatar(size: size, shape: shape, fill: fill) { _ in Text("+\(layout.hidden)").scaledFont(size.points < 16 ? size.points * 0.38 : Swift.max(size.points * 0.38, 9), weight: .semibold).monospacedDigit() }
                    .foregroundStyle(.secondary)
                    .offset(x: open ? CGFloat(shown.count) * travel : 0)
                    .animation(reduceMotion ? nil : spring.delay(Double(shown.count) * 0.02), value: open)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
        }
        .padding(.trailing, open ? spread : Tokens.Space.none)
        .contentShape(Rectangle())
        // in a transaction of its own, so whatever sits beside the group moves with it instead of jumping to its new place
        .onHover { inside in withAnimation(reduceMotion ? nil : .smooth(duration: 0.26)) { hovering = inside } }
        .accessibilityElement(children: .ignore).accessibilityLabel(label)
    }
}

/// Cuts from an avatar the shape of the next one, a little larger, where it covers it.
private struct CutForNext: ViewModifier {
    let active: Bool
    let side: CGFloat
    let overlap: CGFloat
    let gap: CGFloat
    let shape: AvatarShape

    func body(content: Content) -> some View {
        if active {
            content.mask {
                Rectangle().overlay(alignment: .leading) {
                    AvatarFrame(shape: shape, side: side + 2 * gap).frame(width: side + 2 * gap, height: side + 2 * gap)
                        .offset(x: side - overlap - gap).blendMode(.destinationOut)
                }
                .compositingGroup()
            }
        } else {
            content
        }
    }
}
#endif
