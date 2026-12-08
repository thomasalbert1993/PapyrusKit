import Foundation

/// A block containing some `PDFDrawableElement` instances.
///
/// The `PDFBlock` instances are wrapped into `PDFSection` instances.
///
/// Their origin is `[0;_]` relative to their parent section (inside section margins),
/// and their size is defined by their content.
///
/// Blocks are always drawn one above the other, you can not draw two blocks side by side (in a same section).
///
public struct PDFBlock {

    /// The block contents.
    public var elements: [PDFDrawableElement]

    /// The block own margins.
    public var margins: PDFEdgeInsets

    /// Indicates whether the top margin should be cleared when the block is drawn
    /// at the top of a column/section.
    public var clearsTopMarginWhenIsTopBlock: Bool

    /// Indicates whether the block should be drawn on a new column/page
    /// if it's the last one fitting space.
    public var prefersNotBeingLastBlock: Bool

    public init(
        elements: [PDFDrawableElement],
        margins: PDFEdgeInsets = .zero,
        clearsTopMarginWhenIsTopBlock: Bool = false,
        prefersNotBeingLastBlock: Bool = false
    ) {
        self.elements = elements
        self.margins = margins
        self.clearsTopMarginWhenIsTopBlock = clearsTopMarginWhenIsTopBlock
        self.prefersNotBeingLastBlock = prefersNotBeingLastBlock
    }

    /// The block rendering size (in dots), including margins.
    public var size: CGSize {
        var size = CGSize()
        for element in elements {
            size.width = max(size.width, element.relativeFrame.maxX)
            size.height = max(size.height, element.relativeFrame.maxY)
        }
        return .init(
            width: size.width + margins.left + margins.right,
            height: size.height + margins.top + margins.bottom
        )
    }

    /// The commands drawing the block at a given position.
    ///
    /// Each element's commands are moved to the block's position, between a save and a
    /// restore of the graphics state.
    ///
    /// - Parameter origin: The absolute origin.
    /// - Parameter info: Where the block is being drawn (page, position on the page),
    ///   handed to its elements.
    ///
    /// - Returns: The commands, in page coordinates.
    public func commands(at origin: CGPoint, info: PDFDrawableElement.DrawingInfo = .standalone) -> [PDFDrawingCommand] {
        let contentOrigin = CGPoint(x: origin.x + margins.left, y: origin.y + margins.top)
        return elements.flatMap { element in
            element.commands(movedTo: contentOrigin, info: info)
        }
    }
}
