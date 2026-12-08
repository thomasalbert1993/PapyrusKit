import Foundation

/// How the lines of a text line up in their box.
public enum PDFTextAlignment: Hashable, Sendable, CaseIterable {
    case left
    case center
    case right
    /// Both edges, the last line on the left.
    case justified
}

/// A piece of text in a single style.
public struct PDFTextRun: Hashable, Sendable {

    /// The text.
    public var string: String
    /// The font.
    public var font: PDFFont
    /// The text color.
    public var color: PDFColor
    /// Whether the text is underlined.
    public var isUnderlined: Bool
    /// Whether the text is struck through.
    public var isStruckThrough: Bool

    /// Creates a run.
    ///
    /// - Parameter string: The text.
    /// - Parameter font: The font.
    /// - Parameter color: The text color.
    /// - Parameter underlined: Whether the text is underlined.
    /// - Parameter strikethrough: Whether the text is struck through.
    public init(_ string: String, font: PDFFont, color: PDFColor = .black, underlined: Bool = false, strikethrough: Bool = false) {
        self.string = string
        self.font = font
        self.color = color
        self.isUnderlined = underlined
        self.isStruckThrough = strikethrough
    }
}

/// A styled text: runs one after the other, laid out as a paragraph.
///
/// It is what `AttributedString` is to UIKit, reduced to what a PDF needs, and portable.
/// Runs join with `+`:
///
/// ```swift
/// let title = PDFText("Camera", font: bold) + PDFText(" · 2 lenses", font: regular, color: .gray)
/// ```
///
/// The lines break at word boundaries.
///
public struct PDFText: Hashable, Sendable {

    /// The runs, in reading order.
    public var runs: [PDFTextRun]
    /// How the lines line up.
    public var alignment: PDFTextAlignment
    /// The height of every line, the font's own when `nil`.
    public var lineHeight: CGFloat?

    /// Creates a text from its runs.
    ///
    /// - Parameter runs: The runs, in reading order.
    /// - Parameter alignment: How the lines line up.
    /// - Parameter lineHeight: The height of every line, the font's own when `nil`.
    public init(runs: [PDFTextRun], alignment: PDFTextAlignment = .left, lineHeight: CGFloat? = nil) {
        self.runs = runs
        self.alignment = alignment
        self.lineHeight = lineHeight
    }

    /// Creates a text in a single style.
    ///
    /// - Parameter string: The text.
    /// - Parameter font: The font.
    /// - Parameter color: The text color.
    /// - Parameter underlined: Whether the text is underlined.
    /// - Parameter strikethrough: Whether the text is struck through.
    public init(_ string: String, font: PDFFont, color: PDFColor = .black, underlined: Bool = false, strikethrough: Bool = false) {
        self.init(runs: [PDFTextRun(string, font: font, color: color, underlined: underlined, strikethrough: strikethrough)])
    }

    /// The whole text, without its styles.
    public var string: String {
        runs.map(\.string).joined()
    }

    /// Whether there is no character to draw.
    public var isEmpty: Bool {
        runs.allSatisfy(\.string.isEmpty)
    }

    /// The runs of both texts, with the paragraph style of the first.
    public static func + (lhs: PDFText, rhs: PDFText) -> PDFText {
        var text = lhs
        text.runs += rhs.runs
        return text
    }

    /// Appends the runs of a text, keeping this one's paragraph style.
    public static func += (lhs: inout PDFText, rhs: PDFText) {
        lhs.runs += rhs.runs
    }
}
