import Foundation

/// A font: the platform's system font at a weight, or a font by its PostScript name, upright
/// or italic.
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
    /// Whether the font is italic. An engine finding no italic for the font draws it upright.
    ///
    /// A font by its PostScript name may be italic already (`"Satoshi-Italic"`): it stays so.
    public var isItalic: Bool

    /// Creates a font.
    ///
    /// - Parameter name: Which font.
    /// - Parameter size: The point size.
    /// - Parameter isItalic: Whether the font is italic.
    public init(name: Name, size: CGFloat, isItalic: Bool = false) {
        self.name = name
        self.size = size
        self.isItalic = isItalic
    }

    /// The platform's system font.
    ///
    /// - Parameter size: The point size.
    /// - Parameter weight: The weight.
    /// - Parameter italic: Whether the font is italic.
    ///
    /// - Returns: The font.
    public static func system(size: CGFloat, weight: Weight = .regular, italic: Bool = false) -> PDFFont {
        .init(name: .system(weight: weight), size: size, isItalic: italic)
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
        .init(name: name, size: size, isItalic: isItalic)
    }

    /// The same font, italic or upright.
    ///
    /// - Parameter isItalic: Whether the font is italic.
    ///
    /// - Returns: The font.
    public func italic(_ isItalic: Bool = true) -> PDFFont {
        .init(name: name, size: size, isItalic: isItalic)
    }
}
