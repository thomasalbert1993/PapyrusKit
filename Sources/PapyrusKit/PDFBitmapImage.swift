#if canImport(UIKit)

import Foundation
import os
import UIKit

/// An element for drawing a bitmap on a PDF: a photo, a picture rendered beforehand.
///
/// The drawing commands only name their images (`PDFImageReference`): the bitmap itself is
/// kept by the engine drawing the document, which the image is created with —
/// `renderer.engine` in a template. Clip it with a `PDFDrawingCommand.clip` before it to
/// round its corners or give it any other shape.
///
/// The image lands in the layout as a `PDFDrawingCommand.image`, which only
/// `CoreGraphicsPDFEngine` draws, in the bitmap's own colors: another engine skips it.
///
public struct PDFBitmapImage: Sendable {

    /// The reference the engine draws the image from.
    public let reference: PDFImageReference

    /// The drawn size, in points.
    public let outputSize: CGSize


    //--------------------
    // MARK: Initializers
    //--------------------

    /// Creates the image, kept by the engine for the documents it draws.
    ///
    /// - Parameter image: The bitmap.
    /// - Parameter size: The drawn size, the image's own size (in points) when `nil`.
    /// - Parameter engine: The engine drawing the document, `renderer.engine`: a Core
    ///   Graphics one keeps the bitmap, another one draws nothing.
    public init(_ image: UIImage, size: CGSize? = nil, engine: any PDFRenderingEngine) {
        let name = UUID().uuidString
        (engine as? CoreGraphicsPDFEngine)?.bitmaps.add(image, named: name)
        self.reference = .init(kind: Self.kind, name: name)
        self.outputSize = size ?? image.size
    }


    //---------------
    // MARK: Drawing
    //---------------

    /// Makes a drawable element for the image.
    ///
    /// - Parameter origin: The image origin (relative to block).
    ///
    /// - Returns: The generated `PDFDrawableElement`.
    public func makeDrawableElement(at origin: CGPoint) -> PDFDrawableElement {
        let frame = CGRect(origin: origin, size: outputSize)
        return .init(relativeFrame: frame, commands: [.image(reference, frame: frame)])
    }

    /// The kind of the bitmaps' references.
    static let kind = "bitmap"
}

/// The bitmaps a Core Graphics engine keeps for the documents it draws (`PDFBitmapImage`),
/// by name. Safe from any thread.
final class PDFBitmapStore: Sendable {

    /// Keeps a bitmap.
    ///
    /// - Parameter image: The bitmap.
    /// - Parameter name: The name its reference carries.
    func add(_ image: UIImage, named name: String) {
        images.withLock { $0[name] = image }
    }

    /// Draws a bitmap from its reference, nothing when the store doesn't keep it.
    ///
    /// - Parameter reference: The reference.
    /// - Parameter frame: The image frame, the bitmap scaled to it.
    /// - Parameter context: The `CGContext` to draw into.
    func draw(_ reference: PDFImageReference, in frame: CGRect, context: CGContext) {
        guard let image = images.withLock({ $0[reference.name] }) else { return }
        UIGraphicsPushContext(context)
        image.draw(in: frame)
        UIGraphicsPopContext()
    }

    private let images = OSAllocatedUnfairLock<[String: UIImage]>(initialState: [:])
}

#endif
