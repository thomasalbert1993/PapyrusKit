import Foundation

/// The size of a laid out text, and where its last glyph ends.
public struct PDFTextMetrics: Equatable, Sendable {

    /// The size the lines take.
    public var size: CGSize
    /// The bottom right corner of the last glyph, from the top left corner of the text;
    /// `nil` when the text is empty.
    public var lastGlyphBottomRight: CGPoint?

    /// Creates metrics.
    ///
    /// - Parameter size: The size the lines take.
    /// - Parameter lastGlyphBottomRight: The bottom right corner of the last glyph.
    public init(size: CGSize, lastGlyphBottomRight: CGPoint?) {
        self.size = size
        self.lastGlyphBottomRight = lastGlyphBottomRight
    }
}

/// Measures texts: the only thing the layout asks of the platform.
///
/// The engine that draws a document measures its texts too, so that a text it draws fits
/// the room the layout gave it.
///
public protocol PDFTextMeasuring: Sendable {

    /// Lays out a text and measures it.
    ///
    /// The lines break at word boundaries, with no room around them.
    ///
    /// - Parameter text: The text, with its alignment and line height.
    /// - Parameter width: The width of the box the text is laid out in, unbounded when `nil`.
    ///
    /// - Returns: The metrics.
    func measure(_ text: PDFText, width: CGFloat?) -> PDFTextMetrics
}

/// A platform's PDF engine: it measures the texts for the layout, then draws the pages.
///
/// `PapyrusKit` provides the Core Graphics one, on iOS. Another platform provides its own
/// and reuses the whole layout:
///
/// ```swift
/// struct CanvasEngine: PDFRenderingEngine {
///     func measure(_ text: PDFText, width: CGFloat?) -> PDFTextMetrics { … }
///     func render(_ document: PDFLaidOutDocument) throws -> Data {
///         for page in document.pages {
///             for command in page.commands { … } // plays each command
///         }
///     }
/// }
///
/// let renderer = PDFRenderer(layout: .default, engine: CanvasEngine())
/// ```
///
public protocol PDFRenderingEngine: PDFTextMeasuring {

    /// Draws a laid out document.
    ///
    /// - Parameter document: The document, its pages and their commands.
    ///
    /// - Returns: The PDF data.
    func render(_ document: PDFLaidOutDocument) throws -> Data
}

/// A laid out document: its pages, each a list of drawing commands.
///
/// It is what the layout hands the engine. Everything is placed: the engine only plays the
/// commands, in order, page after page.
///
public struct PDFLaidOutDocument: Equatable, Sendable {

    /// A page.
    public struct Page: Equatable, Sendable {

        /// The drawing commands, in page coordinates (origin at the top left, y going down).
        public var commands: [PDFDrawingCommand]

        /// Creates a page.
        ///
        /// - Parameter commands: The drawing commands.
        public init(commands: [PDFDrawingCommand]) {
            self.commands = commands
        }
    }

    /// The file's metadata.
    public struct Metadata: Hashable, Sendable {

        /// The author name.
        public var author: String?
        /// The creator, like a website URL.
        public var creator: String?

        /// Creates metadata.
        ///
        /// - Parameter author: The author name.
        /// - Parameter creator: The creator, like a website URL.
        public init(author: String? = nil, creator: String? = nil) {
            self.author = author
            self.creator = creator
        }
    }

    /// The size of every page, in points.
    public var pageSize: CGSize
    /// The file's metadata.
    public var metadata: Metadata
    /// The pages, in order.
    public var pages: [Page]

    /// Creates a document.
    ///
    /// - Parameter pageSize: The size of every page, in points.
    /// - Parameter metadata: The file's metadata.
    /// - Parameter pages: The pages, in order.
    public init(pageSize: CGSize, metadata: Metadata = .init(), pages: [Page]) {
        self.pageSize = pageSize
        self.metadata = metadata
        self.pages = pages
    }
}
