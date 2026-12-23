import Foundation

public func isHalfCovered(_ piece: CGRect, by floating: CGRect) -> Bool {
    floating.isEmpty == false && piece.intersects(floating)
}
