#if canImport(UIKit) && canImport(SwiftUI)

import Foundation
import SwiftUI
import UIKit

/// An element for drawing a vector image on a PDF, kept as vector paths.
///
/// Two sources are supported:
/// - an SF Symbol, sized like text by a point size and a weight;
/// - an image from an asset catalog stored as vectors: an SVG or a PDF with
///   *Preserve Vector Data* checked.
///
/// A `UIImage` drawn into a PDF context is embedded as a bitmap, symbols and vector assets
/// included. `PDFVectorImage` draws through SwiftUI's `ImageRenderer` instead, which keeps
/// them resolution-independent.
///
/// The image lands in the layout as a `PDFDrawingCommand.image`, which only
/// `CoreGraphicsPDFEngine` draws: another platform's engine skips it.
///
/// `ImageRenderer` only runs on the main thread: when the PDF renders on another thread,
/// the measurement and the drawing synchronously hop to the main one. Don't render on a
/// background thread the main thread is waiting on.
///
public struct PDFVectorImage: Sendable {

    /// Where the image comes from.
    public enum Source: Sendable {

        /// An SF Symbol, by name.
        ///
        /// - Parameter name: The symbol name, as in `UIImage(systemName:)`.
        /// - Parameter pointSize: The symbol point size, like a font's.
        /// - Parameter weight: The symbol weight, like a font's.
        case symbol(_ name: String, pointSize: CGFloat, weight: Font.Weight = .regular)

        /// An image from an asset catalog, stored as vectors (SVG, or PDF with *Preserve
        /// Vector Data* checked).
        ///
        /// - Parameter name: The asset name, as in `UIImage(named:)`.
        /// - Parameter bundle: The bundle holding the asset catalog, the main bundle when `nil`.
        /// - Parameter size: The drawn size, the asset's own size when `nil`.
        case asset(_ name: String, bundle: Bundle? = nil, size: CGSize? = nil)
    }

    /// The image source.
    public let source: Source

    /// The color to draw the image in, `nil` for its own colors.
    ///
    /// A symbol without a color draws in black; an asset without a color keeps its
    /// original colors.
    public let color: UIColor?

    /// The drawn size, in points.
    public let outputSize: CGSize


    //--------------------
    // MARK: Initializers
    //--------------------

    /// Creates the image, `nil` when the source names no symbol or asset.
    ///
    /// - Parameter source: The image source.
    /// - Parameter color: The color to draw the image in, `nil` for its own colors.
    public init?(_ source: Source, color: UIColor? = nil) {
        switch source {
            case .symbol(let name, _, _):
                guard UIImage(systemName: name) != nil else { return nil }
            case .asset(let name, let bundle, _):
                guard UIImage(named: name, in: bundle, with: nil) != nil else { return nil }
        }

        self.source = source
        self.color = color
        self.outputSize = Self.onMainThread {
            var size = CGSize.zero
            Self.renderer(for: source, color: color).render { renderedSize, _ in
                size = renderedSize
            }
            return size
        }
    }


    //---------------
    // MARK: Drawing
    //---------------

    /// The reference the engine draws the image from.
    public var reference: PDFImageReference {
        var parameters = [String: String]()
        let kind: String
        let name: String
        switch source {
            case .symbol(let symbolName, let pointSize, let weight):
                kind = Self.symbolKind
                name = symbolName
                parameters[Self.pointSizeKey] = String(Double(pointSize))
                parameters[Self.weightKey] = Self.weightNames.first { $0.weight == weight }?.name
            case .asset(let assetName, let bundle, let size):
                kind = Self.assetKind
                name = assetName
                parameters[Self.bundlePathKey] = bundle?.bundlePath
                if let size {
                    parameters[Self.widthKey] = String(Double(size.width))
                    parameters[Self.heightKey] = String(Double(size.height))
                }
        }
        return .init(kind: kind, name: name, parameters: parameters, color: color.map(PDFColor.init))
    }

    /// Makes a drawable element for the image.
    ///
    /// - Parameter origin: The image origin (relative to block).
    ///
    /// - Returns: The generated `PDFDrawableElement`.
    public func makeDrawableElement(at origin: CGPoint) -> PDFDrawableElement {
        let frame = CGRect(origin: origin, size: outputSize)
        return .init(relativeFrame: frame, commands: [.image(reference, frame: frame)])
    }

    /// Draws the image at a given point.
    ///
    /// - Parameter point: The image origin.
    /// - Parameter context: The `CGContext` to draw into.
    public func draw(at point: CGPoint, in context: CGContext) {
        Self.draw(source: source, color: color, in: CGRect(origin: point, size: outputSize), context: context)
    }

    /// Draws an image from its reference, nothing when it names no vector image.
    ///
    /// - Parameter reference: The reference.
    /// - Parameter frame: The image frame.
    /// - Parameter context: The `CGContext` to draw into.
    static func draw(_ reference: PDFImageReference, in frame: CGRect, context: CGContext) {
        guard let source = source(of: reference) else { return }
        draw(source: source, color: reference.color?.uiColor, in: frame, context: context)
    }


    //---------------
    // MARK: Private
    //---------------

    private static let symbolKind = "symbol"
    private static let assetKind = "asset"
    private static let pointSizeKey = "pointSize"
    private static let weightKey = "weight"
    private static let bundlePathKey = "bundlePath"
    private static let widthKey = "width"
    private static let heightKey = "height"

    private static let weightNames: [(weight: Font.Weight, name: String)] = [
        (.ultraLight, "ultraLight"), (.thin, "thin"), (.light, "light"),
        (.regular, "regular"), (.medium, "medium"), (.semibold, "semibold"),
        (.bold, "bold"), (.heavy, "heavy"), (.black, "black"),
    ]

    /// The source a reference names, `nil` for another kind of image.
    private static func source(of reference: PDFImageReference) -> Source? {
        let parameters = reference.parameters
        switch reference.kind {
            case symbolKind:
                guard let pointSize = parameters[pointSizeKey].flatMap(Double.init) else { return nil }
                let weight = weightNames.first { $0.name == parameters[weightKey] }?.weight ?? .regular
                return .symbol(reference.name, pointSize: pointSize, weight: weight)
            case assetKind:
                let bundle = parameters[bundlePathKey].flatMap(Bundle.init(path:))
                var size: CGSize?
                if let width = parameters[widthKey].flatMap(Double.init), let height = parameters[heightKey].flatMap(Double.init) {
                    size = CGSize(width: width, height: height)
                }
                return .asset(reference.name, bundle: bundle, size: size)
            default:
                return nil
        }
    }

    /// Draws a source scaled to a frame.
    private static func draw(source: Source, color: UIColor?, in frame: CGRect, context: CGContext) {
        nonisolated(unsafe) let context = context
        onMainThread {
            renderer(for: source, color: color).render { renderedSize, draw in
                // The renderer draws in a bottom-left origin space: flip the UIKit context
                // around the image frame, scaled to it.
                context.saveGState()
                context.translateBy(x: frame.minX, y: frame.maxY)
                if renderedSize.width > 0, renderedSize.height > 0 {
                    context.scaleBy(x: frame.width / renderedSize.width, y: -frame.height / renderedSize.height)
                } else {
                    context.scaleBy(x: 1, y: -1)
                }
                draw(context)
                context.restoreGState()
            }
        }
    }

    @MainActor
    private static func renderer(for source: Source, color: UIColor?) -> ImageRenderer<AnyView> {
        let view: AnyView
        switch source {
            case .symbol(let name, let pointSize, let weight):
                view = AnyView(
                    Image(systemName: name)
                        .font(.system(size: pointSize, weight: weight))
                        .foregroundStyle(color.map { Color(uiColor: $0) } ?? .black)
                )

            case .asset(let name, let bundle, let size):
                let image = Image(name, bundle: bundle)
                    .renderingMode(color == nil ? .original : .template)
                    .resizable()
                let naturalSize = UIImage(named: name, in: bundle, with: nil)?.size ?? .zero
                let frameSize = size ?? naturalSize
                view = AnyView(
                    image
                        .foregroundStyle(color.map { Color(uiColor: $0) } ?? .black)
                        .frame(width: frameSize.width, height: frameSize.height)
                )
        }
        return ImageRenderer(content: view)
    }

    /// Runs the work on the main thread, synchronously.
    private static func onMainThread<T: Sendable>(_ work: @MainActor () -> T) -> T {
        if Thread.isMainThread {
            return MainActor.assumeIsolated(work)
        }
        return DispatchQueue.main.sync(execute: work)
    }
}

#endif
