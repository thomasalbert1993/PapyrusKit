import Foundation

/// Insets around a rectangle, like margins.
///
public struct PDFEdgeInsets: Hashable, Sendable {

    /// The top inset.
    public var top: CGFloat
    /// The left inset.
    public var left: CGFloat
    /// The bottom inset.
    public var bottom: CGFloat
    /// The right inset.
    public var right: CGFloat

    /// Creates insets.
    ///
    /// - Parameter top: The top inset.
    /// - Parameter left: The left inset.
    /// - Parameter bottom: The bottom inset.
    /// - Parameter right: The right inset.
    public init(top: CGFloat = 0, left: CGFloat = 0, bottom: CGFloat = 0, right: CGFloat = 0) {
        self.top = top
        self.left = left
        self.bottom = bottom
        self.right = right
    }

    /// The same inset on every edge.
    ///
    /// - Parameter inset: The inset.
    public init(all inset: CGFloat) {
        self.init(top: inset, left: inset, bottom: inset, right: inset)
    }

    /// No inset.
    public static let zero = PDFEdgeInsets()
}
