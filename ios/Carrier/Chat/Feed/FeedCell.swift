import UIKit

/// A cell as wide as the layout says and as tall as its row needs: the default asks the content for the width it would like, which for text is one long line.
final class FeedCell: UICollectionViewCell {
    /// The height the layout measured for the row, for the first time the collection asks the cell how tall it is after it was made: the answer is what the layout already has, so the row's view is not laid out to find it again.
    /// Whatever asks later (the row's content changed size) is measured; so is a question that comes after `until`, which is not the first.
    var known: (height: CGFloat, until: CFTimeInterval)?
    /// What the cell measured, for the question that follows at once when the layout takes it (the collection asks again to confirm): it is answered with the same.
    var measured: (height: CGFloat, at: CFTimeInterval)?
    var grows = false
    /// A row is as tall as its content wherever it sits: UIKit gives a cell under the bar or the home indicator that safe area, and the hosted view would add it to the height it asks for.
    override var safeAreaInsets: UIEdgeInsets { .zero }
    /// How many times the cell was asked how tall it is, and how many of those it answered with what the layout had, for the numbers.
    nonisolated(unsafe) static var fitted = 0
    nonisolated(unsafe) static var skipped = 0

    override func prepareForReuse() {
        super.prepareForReuse()
        known = nil
        measured = nil
    }

    override func preferredLayoutAttributesFitting(_ attributes: UICollectionViewLayoutAttributes) -> UICollectionViewLayoutAttributes {
        if let known, CACurrentMediaTime() < known.until, abs(known.height - attributes.size.height) < 0.5 {
            self.known = nil
            FeedCell.skipped += 1
            return attributes
        }
        known = nil
        if grows == false, let measured, CACurrentMediaTime() - measured.at < 0.2, abs(measured.height - attributes.size.height) < 0.5 {
            self.measured = nil
            FeedCell.skipped += 1
            return attributes
        }
        FeedCell.fitted += 1
        let size = contentView.systemLayoutSizeFitting(
            CGSize(width: attributes.size.width, height: UIView.layoutFittingCompressedSize.height), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
        let fitted = attributes.copy() as! UICollectionViewLayoutAttributes
        fitted.size = CGSize(width: attributes.size.width, height: size.height)
        measured = (size.height, CACurrentMediaTime())
        return fitted
    }
}

/// The collection that says when it laid itself out, so the feed can keep the end in view after each pass.
final class FeedCollectionView: UICollectionView {
    var afterLayout: (() -> Void)?
    /// VoiceOver's three-finger scroll was asked: it moves with an animation of its own, as a drag does, and it is the person's.
    var assistiveScroll: (() -> Void)?

    override func accessibilityScroll(_ direction: UIAccessibilityScrollDirection) -> Bool {
        assistiveScroll?()
        return super.accessibilityScroll(direction)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        afterLayout?()
    }

    /// The keyboard came or went, or the box or an approval under the feed changed height: the room the rows have moved, and the end is gone to again when the person was at it.
    override func adjustedContentInsetDidChange() {
        super.adjustedContentInsetDidChange()
        afterLayout?()
    }
}
