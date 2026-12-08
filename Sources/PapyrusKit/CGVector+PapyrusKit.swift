#if canImport(CoreGraphics)

import CoreGraphics
import Foundation

extension CGRect {

    /// Translates the rect by a given vector.
    ///
    /// - Parameter vector: The translating vector.
    ///
    /// - Returns: The translated rect.
    public func offsetBy(vector: CGVector) -> CGRect {
        offsetBy(dx: vector.dx, dy: vector.dy)
    }
}

extension CGPoint {

    /// Translates the point by a given vector.
    ///
    /// - Parameter vector: The translating vector.
    public mutating func add(vector: CGVector) {
        x += vector.dx
        y += vector.dy
    }

    /// Gets the equivalent point translated by a given vector.
    ///
    /// - Parameter vector: The translating vector.
    ///
    /// - Returns: The translated point.
    public func adding(vector: CGVector) -> CGPoint {
        var point = self
        point.add(vector: vector)
        return point
    }

}

#endif
