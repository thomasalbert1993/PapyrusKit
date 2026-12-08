import Foundation

/// A color, in the sRGB space, with an opacity.
///
/// Engines turn it into their platform's own color.
///
public struct PDFColor: Hashable, Sendable {

    /// The red component, from 0 to 1.
    public var red: Double
    /// The green component, from 0 to 1.
    public var green: Double
    /// The blue component, from 0 to 1.
    public var blue: Double
    /// The opacity, from 0 (transparent) to 1 (opaque).
    public var alpha: Double

    /// Creates a color from its components.
    ///
    /// - Parameter red: The red component, from 0 to 1.
    /// - Parameter green: The green component, from 0 to 1.
    /// - Parameter blue: The blue component, from 0 to 1.
    /// - Parameter alpha: The opacity, from 0 to 1.
    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    /// Creates a gray.
    ///
    /// - Parameter white: The gray level, from 0 (black) to 1 (white).
    /// - Parameter alpha: The opacity, from 0 to 1.
    public init(white: Double, alpha: Double = 1) {
        self.init(red: white, green: white, blue: white, alpha: alpha)
    }

    /// Creates a color from a `0xRRGGBB` value.
    ///
    /// - Parameter hex: The color, as `0xRRGGBB`.
    /// - Parameter alpha: The opacity, from 0 to 1.
    public init(hex: UInt32, alpha: Double = 1) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            alpha: alpha
        )
    }

    /// The same color with another opacity.
    ///
    /// - Parameter alpha: The opacity, from 0 to 1.
    ///
    /// - Returns: The color.
    public func withAlpha(_ alpha: Double) -> PDFColor {
        var color = self
        color.alpha = alpha
        return color
    }

    /// Black.
    public static let black = PDFColor(white: 0)
    /// White.
    public static let white = PDFColor(white: 1)
    /// Gray, half way between black and white.
    public static let gray = PDFColor(white: 0.5)
    /// Red.
    public static let red = PDFColor(red: 1, green: 0, blue: 0)
    /// Green.
    public static let green = PDFColor(red: 0, green: 1, blue: 0)
    /// Blue.
    public static let blue = PDFColor(red: 0, green: 0, blue: 1)
    /// Fully transparent.
    public static let clear = PDFColor(white: 0, alpha: 0)
}
