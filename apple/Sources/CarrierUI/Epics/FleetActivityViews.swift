#if os(macOS) // macOS only: the Fleet activity belongs to the Mac app (docs/specs/fleet-live-activity.md)
import CarrierCore
import SwiftUI

// What the widget extension draws of the Fleet activity (`macos/Sources/FleetActivity`), each form from the value the app sent. macOS draws them over black, in a light appearance too, so the colours are the dark ones.
// The measures of the open view are the ones the person chose: docs/research/mac-live-activity-spike.md#the-open-view-the-baseline.

extension FleetActivityContent.Tone {
    /// `stale`: there has been no news for so long that it is no longer a fact.
    func color(stale: Bool) -> Color {
        if stale { return .fleetActivityQuiet }
        return switch self {
        case .working: Color(RGBA(hex: Tokens.Status.working.dark))
        case .needsYou: Color(RGBA(hex: Tokens.Status.attention.dark))
        case .failed: Color(RGBA(hex: Tokens.Status.failed.dark))
        case .ready: Color(RGBA(hex: Tokens.Status.done.dark))
        case .waiting: .fleetActivityQuiet
        }
    }
}

extension Color {
    fileprivate static let fleetActivityQuiet = Color.white.opacity(0.55)
}

/// The mark of Carrier as the activity wears it: drawn to a bitmap first, because macOS keeps an SVG of an activity's view as a filled box.
public struct FleetActivityMark: View {
    private let height: CGFloat

    public init(height: CGFloat = 11) { self.height = height }

    /// Four times the tallest it is drawn at, so it is sharp on any screen.
    static let drawn: NSImage = {
        let mark = BrandLogo.mark
        guard mark.size.height > 0 else { return mark }
        let size = NSSize(width: (44 * mark.size.width / mark.size.height).rounded(), height: 44)
        var rect = NSRect(origin: .zero, size: size)
        return mark.cgImage(forProposedRect: &rect, context: nil, hints: nil).map { NSImage(cgImage: $0, size: size) } ?? mark
    }()

    public var body: some View {
        Image(nsImage: Self.drawn).renderingMode(.template).resizable().aspectRatio(contentMode: .fit).frame(height: height)
            .accessibilityLabel(Copy.appName())
    }
}

/// The step in a word, beside the camera or at the end of the open view's first row.
public struct FleetActivityStep: View {
    private let epic: FleetActivityContent.Epic
    private let stale: Bool

    public init(_ epic: FleetActivityContent.Epic, stale: Bool) { (self.epic, self.stale) = (epic, stale) }

    public var body: some View {
        Text(epic.step).scaledFont(14, weight: .semibold).foregroundStyle(epic.tone.color(stale: stale)).lineLimit(1)
    }
}

/// What is left beside another app's activity: the mark and the step's symbol, or the slices alone.
public struct FleetActivityNarrow: View {
    private let epic: FleetActivityContent.Epic
    private let stale: Bool

    public init(_ epic: FleetActivityContent.Epic, stale: Bool) { (self.epic, self.stale) = (epic, stale) }

    public var body: some View {
        Group {
            switch epic.narrow {
            case .symbol(let name):
                HStack(spacing: Tokens.Space.s2) {
                    FleetActivityMark(height: 7)
                    Image(systemName: name).scaledFont(10, weight: .semibold).foregroundStyle(epic.tone.color(stale: stale))
                }
            case .count(let count):
                Text(count).scaledFont(12, weight: .semibold).foregroundStyle(epic.tone.color(stale: stale))
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .ignore).accessibilityLabel(epic.step)
    }
}

/// The open view's first row, before the camera: whose it is.
public struct FleetActivityPlace: View {
    private let epic: FleetActivityContent.Epic

    public init(_ epic: FleetActivityContent.Epic) { self.epic = epic }

    public var body: some View {
        HStack(spacing: Tokens.Space.s4) {
            FleetActivityMark()
            Text(epic.repo).scaledFont(14).lineLimit(1)
        }
        .foregroundStyle(Color.fleetActivityQuiet)
    }
}

/// The open view under its first row: the epic and what is being done, or why it stopped and the button to go to it. With a button the words take three lines at most, which keeps the view in the height macOS gives.
public struct FleetActivityWords: View {
    private let epic: FleetActivityContent.Epic
    private let stale: Bool
    private let scheme: String

    /// `scheme`: the one of the app's addresses, which the extension knows by its own identifier.
    public init(_ epic: FleetActivityContent.Epic, stale: Bool, scheme: String = FleetAddress.scheme(ofBundle: Bundle.main.bundleIdentifier)) { (self.epic, self.stale, self.scheme) = (epic, stale, scheme) }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s14) {
            VStack(alignment: .leading, spacing: Tokens.Space.s3) {
                Text(epic.title).scaledFont(18, weight: .semibold).foregroundStyle(.white).lineLimit(epic.titleLines)
                Text(epic.line).scaledFont(15).foregroundStyle(Color.fleetActivityQuiet).lineLimit(epic.button == nil ? 2 : 3 - epic.titleLines)
            }
            if let button = epic.button, let address = button.address.url(scheme: scheme) {
                Link(destination: address) {
                    Text(button.title).scaledFont(16, weight: .semibold).foregroundStyle(.black).lineLimit(1)
                        .frame(maxWidth: .infinity).frame(height: 36)
                        .background(epic.tone.color(stale: stale), in: Capsule())
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Tokens.Space.s20).padding(.bottom, Tokens.Space.s14)
    }
}
#endif
