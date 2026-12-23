// The screens of a place that pushes, as a navigation does: which way each change goes, and what is still drawn while it goes. `PushLayers` (the macOS app, beside the sheet that uses it) draws it.

/// Which way a change of screen goes: to a deeper one, or back to one above.
public enum PushDirection: Equatable, Sendable {
    case forward, back

    public init(from: Int, to: Int) { self = to < from ? .back : .forward }
}

/// A screen of a place that pushes, and how deep it is: the root is 0.
public protocol PushScreen: Hashable {
    var depth: Int { get }
}

/// The screen the person is on and those still going out. A change of screen keeps the one left until `settle`; going back to one that is still going out takes it back as it is.
public struct PushTrail<Screen: PushScreen> {
    public struct Layer: Identifiable {
        public let screen: Screen
        public fileprivate(set) var leaving: Bool
        /// The way of the last move this screen took part in; nil for the one the place opened on, which comes in from nowhere.
        public fileprivate(set) var direction: PushDirection?
        public var id: Screen { screen }
    }

    public private(set) var current: Screen
    public private(set) var layers: [Layer]

    public init(_ root: Screen) {
        current = root
        layers = [Layer(screen: root, leaving: false, direction: nil)]
    }

    public mutating func go(to screen: Screen) {
        guard screen != current else { return }
        let direction = PushDirection(from: current.depth, to: screen.depth)
        for index in layers.indices where layers[index].screen == current {
            (layers[index].leaving, layers[index].direction) = (true, direction)
        }
        if let index = layers.firstIndex(where: { $0.screen == screen }) {
            (layers[index].leaving, layers[index].direction) = (false, direction)
        } else {
            layers.append(Layer(screen: screen, leaving: false, direction: direction))
        }
        current = screen
    }

    /// Drops the screens that went out, once their motion is over.
    public mutating func settle() { layers.removeAll(where: \.leaving) }
}
