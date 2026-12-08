import Foundation

// On Apple platforms, the geometry types' members (`.zero`…) come from Core Graphics: re-exported
// so that the layout code reads the same everywhere. Elsewhere, Foundation has them.
#if canImport(CoreGraphics)
@_exported import CoreGraphics
#endif

extension CGRect {
    
    /// The center point.
    public var center: CGPoint {
        CGPoint(x: midX, y: midY)
    }
    
    /// The top left point.
    public var topLeft: CGPoint {
        CGPoint(x: minX, y: minY)
    }
    
    /// The top right point.
    public var topRight: CGPoint {
        CGPoint(x: maxX, y: minY)
    }
    
    /// The bottom left point.
    public var bottomLeft: CGPoint {
        CGPoint(x: minX, y: maxY)
    }
    
    /// The bottom right point.
    public var bottomRight: CGPoint {
        CGPoint(x: maxX, y: maxY)
    }
    
    /// Crops the rect from top, with a given height.
    ///
    /// - Parameter height: The output height.
    ///
    /// - Returns: The cropped rect.
    public func topRect(height: CGFloat) -> CGRect {
        var rect = self
        rect.size.height = height
        return rect
    }
    
    /// Crops the rect from bottom, with a given height.
    ///
    /// - Parameter height: The output height.
    ///
    /// - Returns: The cropped rect.
    public func bottomRect(height: CGFloat) -> CGRect {
        var rect = self
        rect.origin.y = rect.maxY - height
        rect.size.height = height
        return rect
    }
}

extension CGPoint {

    /// Multiplies the point coordinate by a given factor.
    ///
    /// - Parameter value: The value to multiply the coordinate by.
    public mutating func multiply(by value: CGFloat) {
        x *= value
        y *= value
    }

    /// Gets the equivalent point with coordinate multiplied by a given factor.
    ///
    /// - Parameter value: The value to multiply the coordinate by.
    public func multiplied(by value: CGFloat) -> CGPoint {
        var point = self
        point.multiply(by: value)
        return point
    }
}
