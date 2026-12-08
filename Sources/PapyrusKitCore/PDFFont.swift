import Foundation

/// A font: the platform's system font at a weight, or a font by its PostScript name.
///
/// Engines resolve it to their platform's own font. A font the platform doesn't have falls
/// back to the system font, at the same size.
///
public struct PDFFont: Hashable, Sendable {

    /// A font weight, from the lightest to the heaviest.
    public enum Weight: Hashable, Sendable, CaseIterable {
        case ultraLight
        case thin
        case light
        case regular
        case medium
        case semibold
        case bold
        case heavy
        case black
    }

    /// Which font.
    public enum Name: Hashable, Sendable {
        /// The platform's system font.
        case system(weight: Weight)
        /// A font by its PostScript name, like `"Satoshi-Bold"`: the name carries the weight.
        case postScript(String)
    }

    /// Which font.
    public var name: Name
    /// The point size.
    public var size: CGFloat

    /// Creates a font.
    ///
    /// - Parameter name: Which font.
    /// - Parameter size: The point size.
    public init(name: Name, size: CGFloat) {
        self.name = name
        self.size = size
    }

    /// The platform's system font.
    ///
    /// - Parameter size: The point size.
    /// - Parameter weight: The weight.
    ///
    /// - Returns: The font.
    public static func system(size: CGFloat, weight: Weight = .regular) -> PDFFont {
        .init(name: .system(weight: weight), size: size)
    }

    /// A font by its PostScript name.
    ///
    /// - Parameter postScriptName: The PostScript name, like `"Satoshi-Bold"`.
    /// - Parameter size: The point size.
    ///
    /// - Returns: The font.
    public static func named(_ postScriptName: String, size: CGFloat) -> PDFFont {
        .init(name: .postScript(postScriptName), size: size)
    }

    /// The same font at another size.
    ///
    /// - Parameter size: The point size.
    ///
    /// - Returns: The font.
    public func withSize(_ size: CGFloat) -> PDFFont {
        .init(name: name, size: size)
    }
}
