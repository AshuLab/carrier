import UIKit
import UIKit.UIGestureRecognizerSubclass

/// Tells where a finger came down on the feed, and nothing else: it fails at once, so no tap, drag or press of the rows or of the list is ever held back or cancelled by it. The feed uses it to know which row a person touched,
/// so that a row which changes height a moment later (a card or a step opened or folded) is known to be their doing, and what they touched is kept where it is.
final class FeedTouchWatcher: UIGestureRecognizer, UIGestureRecognizerDelegate {
    var began: ((CGPoint) -> Void)?

    init() {
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        delegate = self
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if let touch = touches.first, let view { began?(touch.location(in: view)) }
        state = .failed
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}
