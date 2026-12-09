import Foundation

/// How a line ends.
public enum PDFLineCap: Hashable, Sendable, CaseIterable {
    /// Squarely, at the end point.
    case butt
    /// With a half disc beyond the end point.
    case round
    /// With a half square beyond the end point.
    case square
}

/// How a path is stroked.
public struct PDFStrokeStyle: Hashable, Sendable {

    /// The line color.
    public var color: PDFColor
    /// The line width.
    public var width: CGFloat
    /// How the lines end.
    public var lineCap: PDFLineCap

    /// Creates a stroke style.
    ///
    /// - Parameter color: The line color.
    /// - Parameter width: The line width.
    /// - Parameter lineCap: How the lines end.
    public init(color: PDFColor = .black, width: CGFloat, lineCap: PDFLineCap = .butt) {
        self.color = color
        self.width = width
        self.lineCap = lineCap
    }
}

/// An image the engine provides, by name: the platform keeps the image itself.
///
/// Engines that can't draw an image skip it.
public struct PDFImageReference: Hashable, Sendable {

    /// Where the image comes from, in the engine's terms (an SF Symbol, an asset…).
    public var kind: String
    /// The image name.
    public var name: String
    /// Engine-specific details, like a point size or a weight.
    public var parameters: [String: String]
    /// The color to draw the image in, `nil` for its own colors.
    public var color: PDFColor?

    /// Creates a reference.
    ///
    /// - Parameter kind: Where the image comes from, in the engine's terms.
    /// - Parameter name: The image name.
    /// - Parameter parameters: Engine-specific details.
    /// - Parameter color: The color to draw the image in, `nil` for its own colors.
    public init(kind: String, name: String, parameters: [String: String] = [:], color: PDFColor? = nil) {
        self.kind = kind
        self.name = name
        self.parameters = parameters
        self.color = color
    }
}

/// A drawing instruction, which an engine plays on a page.
///
/// The layout turns the elements into commands; the engines only play them. The
/// coordinates are in points, the origin at the top left, y going down.
///
/// The graphics state (the transform and the clipping area) is saved and restored around
/// each element: an element's commands never affect the next one's.
///
public enum PDFDrawingCommand: Equatable, Sendable {

    /// Saves the graphics state (the transform and the clipping area), to restore it later.
    case saveState
    /// Restores the graphics state last saved.
    case restoreState

    /// Moves the origin.
    case translate(x: CGFloat, y: CGFloat)
    /// Scales the coordinates.
    case scale(x: CGFloat, y: CGFloat)
    /// Rotates the coordinates around the origin, clockwise for a positive angle.
    case rotate(radians: CGFloat)

    /// Intersects the clipping area with a path, filled with the nonzero winding rule: what
    /// follows only draws inside it, until the state is restored.
    case clip(PDFPath)

    /// Fills a path.
    case fill(PDFPath, color: PDFColor)
    /// Strokes a path.
    case stroke(PDFPath, style: PDFStrokeStyle)
    /// Fills a path, then strokes it.
    case fillAndStroke(PDFPath, fill: PDFColor, stroke: PDFStrokeStyle)

    /// Draws a text, laid out in a box as wide as the frame, from its top left corner.
    ///
    /// The layout measured the text with the engine (`PDFTextMeasuring`) for that width:
    /// laid out the same way, it fits the frame.
    case text(PDFText, frame: CGRect)

    /// Draws an image the engine provides, scaled to the frame.
    case image(PDFImageReference, frame: CGRect)
}
