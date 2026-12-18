import CarrierCore
import Observation
import SwiftUI

/// The text size the person chose, for the views to read while they draw: a view that reads it while it draws is drawn again when
/// the size changes, so moving the slider in Settings rescales the whole interface at once.
@Observable public final class TextSize {
    public static let shared = TextSize()

    private(set) var percent = TypeScale.stored().percent

    private init() {
        // any change of the defaults: what the slider writes, and what Reset removes
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [self] _ in
            let stored = TypeScale.stored().percent
            if stored != percent { percent = stored }
        }
    }

    public var scale: TypeScale { TypeScale(percent: percent) }
}

/// The monospace settings the person chose, for the views that draw code to read while they draw (the same way as `TextSize`).
@Observable public final class MonospaceStyle {
    public static let shared = MonospaceStyle()

    public private(set) var settings = stored()

    private init() {
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [self] _ in
            let current = Self.stored()
            if current != settings { settings = current }
        }
    }

    private static func stored() -> MonospaceSettings { AppPreferences().monospace.resolved(installed: installedFamilies) }
}

private struct ChatTextStyle: ViewModifier {
    /// The person's bubble (and the brief a subagent was given) has no room between its lines at Normal: only the font and a Loose.
    let bubble: Bool
    @AppStorage(Preference.chatTextSize) private var size
    @AppStorage(Preference.chatLineSpacing) private var spacing

    func body(content: Content) -> some View {
        let points = ChatText.clamped(CGFloat(size))
        content.font(.chat(points)).lineSpacing(bubble ? spacing.extraOverNormal(forSize: points) : spacing.extra(forSize: points))
    }
}

extension View {
    /// The font and line spacing of the text of a message: the chat's own settings, which the text size of the app does not multiply.
    public func chatText(bubble: Bool = false) -> some View { modifier(ChatTextStyle(bubble: bubble)) }
}

private struct ScaledFont: ViewModifier {
    let base: CGFloat
    let weight: Font.Weight?
    let design: Font.Design?
    @Environment(\.textScale) private var scale
    #if os(iOS)
    // the phone's text size (Dynamic Type) scales `base` before the person's: `font` below is a value and cannot read the environment
    @ScaledMetric private var points: CGFloat

    init(base: CGFloat, weight: Font.Weight?, design: Font.Design?) {
        (self.base, self.weight, self.design) = (base, weight, design)
        _points = ScaledMetric(wrappedValue: base, relativeTo: .body)
    }

    func body(content: Content) -> some View { content.font(.system(size: scale.size(points), weight: weight, design: design)) }
    #else
    func body(content: Content) -> some View { content.font(scale.font(base, weight: weight, design: design)) }
    #endif
}

extension TypeScale {
    /// The system font at `base` points scaled by this text size: for a font that is a value (an attributed string's run), where `scaledFont` cannot go.
    public func font(_ base: CGFloat, weight: Font.Weight? = nil, design: Font.Design? = nil) -> Font {
        #if os(iOS)
        .system(size: dynamicSize(base), weight: weight, design: design)
        #else
        .system(size: size(base), weight: weight, design: design)
        #endif
    }
}

extension View {
    /// The system font at `base` points scaled by the person's text size, which the window's root puts on the environment; the way a piece sets a size.
    public func scaledFont(_ base: CGFloat, weight: Font.Weight? = nil, design: Font.Design? = nil) -> some View {
        modifier(ScaledFont(base: base, weight: weight, design: design))
    }
}

extension Font {
    /// The system font of a message at `points`, the chat's own size: the text size of the app does not multiply it.
    public static func chat(_ points: CGFloat, weight: Font.Weight? = nil) -> Font { .system(size: points, weight: weight) }
}
