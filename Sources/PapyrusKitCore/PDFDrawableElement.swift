import Foundation

/// A drawable element defined by its drawing commands and a relative frame.
/// This is the lowest layout level and contains the drawing itself.
///
/// The `PDFDrawableElement` instances are wrapped into `PDFBlock` instances.
///
/// The commands are in the block's coordinates, like `relativeFrame`: the layout moves
/// them to where the block lands.
///
public struct PDFDrawableElement {

    /// Where the element is being drawn: only known at drawing time, once the blocks are
    /// paginated. Lets an element adapt to a page break — a bar running down several
    /// blocks can stop short on a page's last block and start again on the next page's
    /// first.
    ///
    /// Header and footer blocks get their page too, each being the only block of its area.
    public struct DrawingInfo: Hashable, Sendable {
        /// The page index, from 0.
        public let page: Int
        /// The number of pages.
        public let pageCount: Int
        /// Whether the element's block is the first one on its page.
        public let isFirstBlockOnPage: Bool
        /// Whether the element's block is the last one on its page.
        public let isLastBlockOnPage: Bool

        public init(page: Int, pageCount: Int, isFirstBlockOnPage: Bool, isLastBlockOnPage: Bool) {
            self.page = page
            self.pageCount = pageCount
            self.isFirstBlockOnPage = isFirstBlockOnPage
            self.isLastBlockOnPage = isLastBlockOnPage
        }

        /// A single page holding a single block — what a block drawn on its own gets.
        public static let standalone = DrawingInfo(page: 0, pageCount: 1, isFirstBlockOnPage: true, isLastBlockOnPage: true)
    }

    /// The element frame, relative to it's parent `PDFBlock`.
    ///
    /// The parent block's own margin are not taken into account so origin `[0;0]`
    /// refers to the upper left inner point inside margins.
    public let relativeFrame: CGRect

    /// Makes the drawing commands, in the block's coordinates.
    ///
    /// They are played between a save and a restore of the graphics state: the transforms
    /// and clips they apply don't leak into the next elements.
    ///
    /// - Parameter info: Where the element is being drawn (page, position on the page).
    public let commands: (_ info: DrawingInfo) -> [PDFDrawingCommand]

    /// An element drawn the same wherever it lands.
    ///
    /// - Parameter relativeFrame: The element frame, relative to its block.
    /// - Parameter commands: The drawing commands, in the block's coordinates.
    public init(relativeFrame: CGRect, commands: [PDFDrawingCommand]) {
        self.relativeFrame = relativeFrame
        self.commands = { _ in commands }
    }

    /// An element whose drawing depends on where it lands once paginated.
    ///
    /// - Parameter relativeFrame: The element frame, relative to its block.
    /// - Parameter commands: Makes the drawing commands, in the block's coordinates, given
    ///   the page and the block's position on it.
    public init(relativeFrame: CGRect, commands: @escaping (_ info: DrawingInfo) -> [PDFDrawingCommand]) {
        self.relativeFrame = relativeFrame
        self.commands = commands
    }

    /// The element's commands, moved to where its block's content lands.
    ///
    /// - Parameter origin: The absolute origin of the block's content (inside its margins).
    /// - Parameter info: Where the element is being drawn.
    func commands(movedTo origin: CGPoint, info: DrawingInfo) -> [PDFDrawingCommand] {
        [.saveState, .translate(x: origin.x, y: origin.y)] + commands(info) + [.restoreState]
    }
}

extension PDFDrawableElement {

    //-------------------------------
    // MARK: Basic Drawable Elements
    //-------------------------------

    /// Generating a drawable line.
    ///
    /// - Parameter startPoint: The line start point (relative to block).
    /// - Parameter endPoint: The line end point (relative to block).
    /// - Parameter thickness: The line thickness.
    /// - Parameter lineCap: The line cap style.
    /// - Parameter color: The line color.
    ///
    /// - Returns: The generated `DrawableElement`.
    public static func line(
        from startPoint: CGPoint,
        to endPoint: CGPoint,
        thickness: CGFloat,
        lineCap: PDFLineCap = .butt,
        color: PDFColor = .black)
        -> Self
    {
        let frame = CGRect(x: startPoint.x, y: startPoint.y, width: endPoint.x - startPoint.x, height: endPoint.y - startPoint.y)
        return Self.init(relativeFrame: frame, commands: [
            .stroke(.line(from: startPoint, to: endPoint), style: .init(color: color, width: thickness, lineCap: lineCap)),
        ])
    }

    /// Generating a drawable rect.
    ///
    /// - Parameter frame: The rect frame (relative to block).
    /// - Parameter cornerRadius: The rect corner radius.
    /// - Parameter fillColor: The fill color.
    /// - Parameter borderColor: The border color.
    /// - Parameter borderThickness: The border thickness.
    ///
    /// - Returns: The generated `DrawableElement`.
    public static func rect(
        frame: CGRect,
        cornerRadius: CGFloat = 0,
        fillColor: PDFColor? = nil,
        borderColor: PDFColor = .black,
        borderThickness: CGFloat = 0)
        -> Self
    {
        Self.init(relativeFrame: frame, commands: shapeCommands(
            .roundedRect(frame, cornerRadius: cornerRadius),
            fillColor: fillColor,
            borderColor: borderColor,
            borderThickness: borderThickness
        ))
    }

    /// Generating a drawable ellipse.
    ///
    /// - Parameter frame: The ellipse frame (relative to block).
    /// - Parameter fillColor: The fill color.
    /// - Parameter borderColor: The border color.
    /// - Parameter borderThickness: The border thickness.
    ///
    /// - Returns: The generated `DrawableElement`.
    public static func ellipse(
        frame: CGRect,
        fillColor: PDFColor? = nil,
        borderColor: PDFColor = .black,
        borderThickness: CGFloat = 0)
        -> Self
    {
        Self.init(relativeFrame: frame, commands: shapeCommands(
            .ellipse(in: frame),
            fillColor: fillColor,
            borderColor: borderColor,
            borderThickness: borderThickness
        ))
    }

    /// The commands filling and stroking a shape: nothing when it has neither a fill nor
    /// a border.
    static func shapeCommands(
        _ path: PDFPath,
        fillColor: PDFColor?,
        borderColor: PDFColor,
        borderThickness: CGFloat)
        -> [PDFDrawingCommand]
    {
        let stroke = PDFStrokeStyle(color: borderColor, width: borderThickness)
        switch (fillColor, borderThickness > 0) {
            case (let fill?, true):  return [.fillAndStroke(path, fill: fill, stroke: stroke)]
            case (let fill?, false): return [.fill(path, color: fill)]
            case (nil, true):        return [.stroke(path, style: stroke)]
            case (nil, false):       return []
        }
    }
}
