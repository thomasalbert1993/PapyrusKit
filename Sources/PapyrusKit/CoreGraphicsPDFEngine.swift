#if canImport(UIKit)

import Foundation
import UIKit

/// The iOS engine: TextKit measures the texts, Core Graphics draws the pages
/// (`UIGraphicsPDFRenderer`).
///
/// It keeps no state but the bitmaps of its documents (`PDFBitmapImage`): measuring and
/// rendering are safe from any thread, a vector image (`PDFVectorImage`) hopping to the
/// main one.
///
public struct CoreGraphicsPDFEngine: PDFRenderingEngine {

    public init() {}

    /// The bitmaps of the documents the engine draws, shared by its copies.
    let bitmaps = PDFBitmapStore()


    //-----------------
    // MARK: Measuring
    //-----------------

    public func measure(_ text: PDFText, width: CGFloat?) -> PDFTextMetrics {
        let layout = TextLayout(text: NSAttributedString(text), width: width)
        let glyphRange = layout.layoutManager.glyphRange(for: layout.textContainer)

        var lastGlyphBottomRight: CGPoint?
        if glyphRange.length > 0 {
            let lastGlyph = NSRange(location: glyphRange.upperBound - 1, length: 1)
            let bounds = layout.layoutManager.boundingRect(forGlyphRange: lastGlyph, in: layout.textContainer)
            lastGlyphBottomRight = CGPoint(x: bounds.maxX, y: bounds.maxY)
        }
        return .init(size: layout.usedSize, lastGlyphBottomRight: lastGlyphBottomRight)
    }


    //-----------------
    // MARK: Rendering
    //-----------------

    public func render(_ document: PDFLaidOutDocument) throws -> Data {

        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextAuthor: document.metadata.author ?? "",
            kCGPDFContextCreator: document.metadata.creator ?? "",
        ] as [String: Any]

        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: document.pageSize), format: format)

        return renderer.pdfData { context in
            for page in document.pages {
                context.beginPage()
                for command in page.commands {
                    play(command, in: context.cgContext)
                }
            }
        }
    }

    /// Plays a command on a context.
    ///
    /// - Parameter command: The command.
    /// - Parameter context: The context, the current UIKit one (TextKit draws in it).
    public func play(_ command: PDFDrawingCommand, in context: CGContext) {
        switch command {

            case .saveState:
                context.saveGState()
            case .restoreState:
                context.restoreGState()

            case .translate(let x, let y):
                context.translateBy(x: x, y: y)
            case .scale(let x, let y):
                context.scaleBy(x: x, y: y)
            case .rotate(let radians):
                context.rotate(by: radians)

            case .clip(let path):
                context.addPath(path.cgPath)
                context.clip(using: .winding)

            case .fill(let path, let color):
                context.setFillColor(color.uiColor.cgColor)
                context.addPath(path.cgPath)
                context.fillPath(using: .winding)

            case .stroke(let path, let style):
                apply(style, to: context)
                context.addPath(path.cgPath)
                context.strokePath()

            case .fillAndStroke(let path, let fill, let stroke):
                context.setFillColor(fill.uiColor.cgColor)
                apply(stroke, to: context)
                context.addPath(path.cgPath)
                context.drawPath(using: .fillStroke)

            case .text(let text, let frame):
                let layout = TextLayout(text: NSAttributedString(text), width: frame.width)
                layout.layoutManager.drawGlyphs(
                    forGlyphRange: layout.layoutManager.glyphRange(for: layout.textContainer),
                    at: frame.origin
                )

            case .image(let reference, let frame) where reference.kind == PDFBitmapImage.kind:
                bitmaps.draw(reference, in: frame, context: context)

            case .image(let reference, let frame):
                PDFVectorImage.draw(reference, in: frame, context: context)
        }
    }


    //---------------
    // MARK: Private
    //---------------

    private func apply(_ style: PDFStrokeStyle, to context: CGContext) {
        context.setStrokeColor(style.color.uiColor.cgColor)
        context.setLineWidth(style.width)
        let lineCap: CGLineCap = switch style.lineCap {
            case .butt:   .butt
            case .round:  .round
            case .square: .square
        }
        context.setLineCap(lineCap)
    }

    /// A TextKit stack laying out a text in a box of a given width.
    ///
    /// The engine keeps no TextKit object, which aren't thread-safe: it builds a fresh stack
    /// each time it measures or draws.
    private struct TextLayout {
        let textStorage: NSTextStorage
        let textContainer: NSTextContainer
        let layoutManager: NSLayoutManager

        init(text: NSAttributedString, width: CGFloat?) {
            textContainer = NSTextContainer(size: CGSize(width: width ?? .greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
            // No room around the lines: the box's padding is the only inset.
            textContainer.lineFragmentPadding = 0
            layoutManager = NSLayoutManager()
            layoutManager.addTextContainer(textContainer)
            textStorage = NSTextStorage(attributedString: text)
            textStorage.addLayoutManager(layoutManager)
        }

        var usedSize: CGSize {
            layoutManager.usedRect(for: textContainer).size
        }
    }
}

extension PDFPath {

    /// The Core Graphics path.
    public var cgPath: CGPath {
        let path = CGMutablePath()
        for element in elements {
            switch element {
                case .move(let point):
                    path.move(to: point)
                case .line(let point):
                    path.addLine(to: point)
                case .quadCurve(let point, let control):
                    path.addQuadCurve(to: point, control: control)
                case .curve(let point, let control1, let control2):
                    path.addCurve(to: point, control1: control1, control2: control2)
                case .close:
                    path.closeSubpath()
                case .rect(let rect):
                    path.addRect(rect)
                case .roundedRect(let rect, let cornerRadius):
                    // UIKit's continuous corners, as the rounded rectangles elsewhere in the app.
                    path.addPath(UIBezierPath(roundedRect: rect, cornerRadius: cornerRadius).cgPath)
                case .ellipse(let rect):
                    path.addEllipse(in: rect)
            }
        }
        return path
    }
}

#endif
