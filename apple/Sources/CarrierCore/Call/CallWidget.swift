import CoreGraphics
import Foundation

/// The corner of the display the call's floating control opens in.
public enum CallWidgetPosition: String, CaseIterable, Sendable {
    case topLeft, topRight, bottomLeft, bottomRight

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        let which: Copy.CallsWidgetPosition = switch self {
        case .topLeft: .topLeft
        case .topRight: .topRight
        case .bottomLeft: .bottomLeft
        case .bottomRight: .other
        }
        return Copy.callsWidgetPosition(which: which, bundle: bundle, locale: locale)
    }
}

/// The bottom left of a control of `size` in `area` (the display's visible frame): in its corner, or where the person dragged it to. A control that grows stays in its corner.
public func callWidgetOrigin(size: CGSize, in area: CGRect, position: CallWidgetPosition, margin: CGFloat = 24, spot: DictationWidgetSpot? = nil) -> CGPoint {
    if let spot { return dictationWidgetOrigin(size: size, in: area, position: .bottom, spot: spot) }
    let corner = DictationWidgetSpot(x: position == .topLeft || position == .bottomLeft ? 0 : 1, fromTop: position == .topLeft || position == .topRight, gap: 0)
    return dictationWidgetOrigin(size: size, in: area.insetBy(dx: margin, dy: margin), position: .bottom, spot: corner)
}

extension AppPreferences {
    /// Where the person dragged the call's control to; nil while it is in its corner.
    public var callWidgetSpot: DictationWidgetSpot? {
        get { value(Preference.callWidgetSpot).flatMap(DictationWidgetSpot.init(text:)) }
        nonmutating set { store(newValue?.text, for: Preference.callWidgetSpot) }
    }
}

/// What the menu bar icon draws of a call: a pill with a handset and how long it has lasted once it was answered, orange and with a hand while it asks for permission.
public struct CallIcon: Equatable, Sendable {
    public var time: String?
    public var asks: Bool

    public init(time: String? = nil, asks: Bool = false) { (self.time, self.asks) = (time, asks) }

    /// "1:24", or "1:02:05" from an hour on.
    public static func time(_ seconds: Int) -> String {
        let (hours, minutes, rest) = (seconds / 3600, seconds / 60 % 60, seconds % 60)
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, rest) : String(format: "%d:%02d", minutes, rest)
    }
}
