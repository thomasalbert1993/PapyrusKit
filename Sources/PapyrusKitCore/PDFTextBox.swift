import Foundation

/// An element for rendering some text on a PDF.
///
/// It measures its text with an engine (`PDFTextMeasuring`) when created: use the one of
/// the renderer drawing it, `renderer.engine`.
///
public struct PDFTextBox: Sendable {

    /// The text, with the box's alignment and line height.
    public let text: PDFText

    /// The constrained line height.
    public let lineHeight: CGFloat?
    /// The constrained box width.
    public let maxWidth: CGFloat?
    /// The box fixed width.
    public let fixedWidth: CGFloat?
    /// The box fixed height.
    public let fixedHeight: CGFloat?
    /// The text alignment.
    public let textAlignment: PDFTextAlignment

    /// The background color.
    public var backgroundColor: PDFColor?
    /// The border color.
    public var borderColor: PDFColor
    /// The border thickness.
    public var borderThickness: CGFloat
    /// The corner radius.
    public var cornerRadius: CGFloat
    /// The inner padding.
    public let padding: CGSize

    /// The rendering output size.
    public let outputSize: CGSize


    //-----------------
    // MARK: Rendering
    //-----------------

    /// Generating the corresponding `PDFDrawableElement`.
    ///
    /// - Parameter origin: The relative origin.
    ///
    /// - Returns: The generated `PDFDrawableElement`.
    public func makeDrawableElement(at origin: CGPoint) -> PDFDrawableElement {
        .init(relativeFrame: .init(origin: origin, size: outputSize), commands: commands(at: origin))
    }

    /// The commands drawing the box: its background and border, then its text.
    ///
    /// - Parameter point: The box origin.
    ///
    /// - Returns: The commands.
    public func commands(at point: CGPoint) -> [PDFDrawingCommand] {

        // 1) Box

        var commands = PDFDrawableElement.shapeCommands(
            .roundedRect(.init(origin: point, size: outputSize), cornerRadius: cornerRadius),
            fillColor: backgroundColor,
            borderColor: borderColor,
            borderThickness: borderThickness
        )

        // 2) Text

        if !text.isEmpty {
            commands.append(.text(text, frame: .init(origin: textOrigin(whenDrawingAt: point), size: .init(width: containerWidth, height: usedTextHeight))))
        }
        return commands
    }

    /// The bottom right corner of the last glyph, to lay out what follows the text.
    ///
    /// - Parameter origin: The box origin.
    ///
    /// - Returns: The position, the box origin when the text is empty.
    public func lastGlyphBottomRightPosition(whenDrawingAt origin: CGPoint) -> CGPoint {
        guard let lastGlyph = measurer.measure(text, width: containerWidth).lastGlyphBottomRight else { return origin }
        let textOrigin = textOrigin(whenDrawingAt: origin)
        return CGPoint(x: textOrigin.x + lastGlyph.x, y: textOrigin.y + lastGlyph.y)
    }


    //--------------------
    // MARK: Initializers
    //--------------------

    /// The default initializer.
    ///
    /// - Parameter text: The text. Its alignment and line height are the box's.
    /// - Parameter lineHeight: The custom line height.
    /// - Parameter maxWidth: The box max width (including padding).
    /// - Parameter fixedWidth: The box fixed width (including padding).
    /// - Parameter fixedHeight: The box fixed height (including padding), the text being
    ///   vertically centered in it.
    /// - Parameter alignment: The text alignment.
    /// - Parameter backgroundColor: The background color.
    /// - Parameter borderColor: The border color.
    /// - Parameter borderThickness: The border thickness (`0` means no border).
    /// - Parameter cornerRadius: The corner radius.
    /// - Parameter padding: The inner padding.
    /// - Parameter measurer: Measures the text: the engine of the renderer drawing the box.
    public init(
        text: PDFText,
        lineHeight: CGFloat? = nil,
        maxWidth: CGFloat? = nil,
        fixedWidth: CGFloat? = nil,
        fixedHeight: CGFloat? = nil,
        alignment: PDFTextAlignment = .left,
        backgroundColor: PDFColor? = nil,
        borderColor: PDFColor = .black,
        borderThickness: CGFloat = 0,
        cornerRadius: CGFloat = 0,
        padding: CGSize = .zero,
        measurer: any PDFTextMeasuring)
    {
        var text = text
        text.alignment = alignment
        text.lineHeight = lineHeight
        self.text = text
        self.lineHeight = lineHeight
        self.maxWidth = maxWidth
        self.fixedWidth = fixedWidth
        self.fixedHeight = fixedHeight
        self.textAlignment = alignment
        self.backgroundColor = backgroundColor
        self.borderColor = borderColor
        self.borderThickness = borderThickness
        self.cornerRadius = cornerRadius
        self.padding = padding
        self.measurer = measurer

        // Measured in the widest room available, then drawn in a box fitting the text (or
        // the fixed width), which the alignment then applies within.
        let measuringWidth = (fixedWidth ?? maxWidth).map { $0 - 2 * padding.width }
        let textSize = measurer.measure(text, width: measuringWidth).size

        outputSize = CGSize(
            width: fixedWidth ?? textSize.width + 2 * padding.width,
            height: fixedHeight ?? textSize.height + 2 * padding.height
        )
        containerWidth = fixedWidth.map { $0 - 2 * padding.width } ?? textSize.width
        usedTextHeight = textSize.height
    }


    //---------------
    // MARK: Private
    //---------------

    /// Measures the text.
    private let measurer: any PDFTextMeasuring
    /// The width of the box the text is drawn in.
    private let containerWidth: CGFloat
    /// The height the laid out text takes.
    private let usedTextHeight: CGFloat

    /// Where the text's top left corner lands for a box drawn at a given point.
    private func textOrigin(whenDrawingAt point: CGPoint) -> CGPoint {
        // Centered in the box's inner height: the padding is already added below, so it
        // comes off the available room rather than being added on top of the centering.
        var verticalCenteringOffset: CGFloat = 0
        if fixedHeight != nil {
            let innerHeight = outputSize.height - 2 * padding.height
            verticalCenteringOffset = (innerHeight - usedTextHeight) / 2
        }
        return CGPoint(x: point.x + padding.width, y: point.y + padding.height + verticalCenteringOffset)
    }
}
