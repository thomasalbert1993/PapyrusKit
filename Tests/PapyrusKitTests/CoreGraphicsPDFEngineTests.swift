#if canImport(UIKit)

import Foundation
import PDFKit
import Testing
import UIKit
@testable import PapyrusKit

struct CoreGraphicsPDFEngineTests {

    private let engine = CoreGraphicsPDFEngine()


    //-----------------
    // MARK: Measuring
    //-----------------

    @Test("A text is measured as TextKit lays it out, its last glyph ending the line") func measure() throws {
        let font = UIFont.systemFont(ofSize: 14)
        let metrics = engine.measure(.init("Hello, world", font: .init(font)), width: nil)
        let expectedWidth = NSAttributedString(string: "Hello, world", attributes: [.font: font]).size().width

        #expect(abs(metrics.size.width - expectedWidth) < 0.5, "\(metrics.size.width) wide, expected \(expectedWidth)")
        let lastGlyph = try #require(metrics.lastGlyphBottomRight)
        #expect(abs(lastGlyph.x - metrics.size.width) < 0.5)
        #expect(abs(lastGlyph.y - metrics.size.height) < 0.5)
    }

    @Test("A text wraps in the given width") func measureWraps() {
        let text = PDFText("one two three four five six", font: .system(size: 12))
        let line = engine.measure(text, width: nil)
        let wrapped = engine.measure(text, width: line.size.width / 2)

        #expect(wrapped.size.height > line.size.height * 1.5)
        #expect(wrapped.size.width <= line.size.width / 2)
    }

    @Test("An empty text has no last glyph") func measureEmpty() {
        #expect(engine.measure(.init("", font: .system(size: 12)), width: nil).lastGlyphBottomRight == nil)
    }


    //-----------------
    // MARK: Rendering
    //-----------------

    @Test("The author and the creator land in their own metadata fields") func metadata() throws {
        let data = try engine.render(.init(
            pageSize: PDFLayout.default.bounds.size,
            metadata: .init(author: "Jane Doe", creator: "https://example.com"),
            pages: [.init(commands: [])]
        ))
        let attributes = try #require(PDFKit.PDFDocument(data: data)?.documentAttributes)

        #expect(attributes[PDFDocumentAttribute.authorAttribute] as? String == "Jane Doe")
        #expect(attributes[PDFDocumentAttribute.creatorAttribute] as? String == "https://example.com")
    }

    @Test("Every laid out page is a page of the file") func pages() throws {
        let data = try engine.render(.init(pageSize: CGSize(width: 100, height: 100), pages: [.init(commands: []), .init(commands: [])]))

        #expect(PDFKit.PDFDocument(data: data)?.pageCount == 2)
    }

    @Test("A renderer built in a background task renders there") func rendersInBackgroundTask() async throws {
        let data = try await Task.detached {
            let renderer = PDFRenderer(layout: .default)
            renderer.watermark = "DRAFT"
            return try renderer.render()
        }.value

        #expect(PDFKit.PDFDocument(data: data) != nil)
    }

    @Test("A path is filled in its color") func fill() throws {
        let path = try PDFPath(svgPathData: "M0,0 h20 v10 h-20 z")
        let pixels = try draw([.fill(path, color: .red)], width: 20, height: 10)

        #expect(pixels.color(x: 10, y: 5) == [255, 0, 0])
    }

    @Test("A clip keeps what follows inside its path") func clip() throws {
        let pixels = try draw([
            .clip(.rect(CGRect(x: 0, y: 0, width: 10, height: 10))),
            .fill(.rect(CGRect(x: 0, y: 0, width: 20, height: 10)), color: .red),
        ], width: 20, height: 10)

        #expect(pixels.color(x: 5, y: 5) == [255, 0, 0])
        #expect(pixels.color(x: 15, y: 5) == [0, 0, 0])
    }

    @Test("An element's clip doesn't leak into the next one") func clipIsolation() throws {
        let block = PDFBlock(elements: [
            PDFDrawableElement(relativeFrame: .zero, commands: [.clip(.rect(CGRect(x: 0, y: 0, width: 10, height: 10)))]),
            .rect(frame: CGRect(x: 0, y: 0, width: 20, height: 10), fillColor: .red),
        ])
        let pixels = try draw(block.commands(at: .zero), width: 20, height: 10)

        #expect(pixels.color(x: 15, y: 5) == [255, 0, 0])
    }

    @Test("A bitmap is drawn scaled to its frame") func bitmap() throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 1)).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
            UIColor.blue.setFill()
            context.fill(CGRect(x: 1, y: 0, width: 1, height: 1))
        }
        let bitmap = PDFBitmapImage(image, size: CGSize(width: 20, height: 10), engine: engine)
        let pixels = try draw(bitmap.makeDrawableElement(at: .zero).commands(.standalone), width: 20, height: 10)

        #expect(bitmap.outputSize == CGSize(width: 20, height: 10))
        #expect(pixels.color(x: 4, y: 5) == [255, 0, 0])
        #expect(pixels.color(x: 15, y: 5) == [0, 0, 255])
    }

    @Test("A bitmap kept by another engine draws nothing") func bitmapOfAnotherEngine() throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1)).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        let bitmap = PDFBitmapImage(image, size: CGSize(width: 10, height: 10), engine: CoreGraphicsPDFEngine())
        let pixels = try draw(bitmap.makeDrawableElement(at: .zero).commands(.standalone), width: 10, height: 10)

        #expect(pixels.color(x: 5, y: 5) == [0, 0, 0])
    }

    @Test("A bitmap created with a renderer's engine is drawn by it") func rendererBitmap() throws {
        let renderer = PDFRenderer(layout: .default)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1)).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        let bitmap = PDFBitmapImage(image, size: CGSize(width: 10, height: 10), engine: renderer.engine)
        let engine = try #require(renderer.engine as? CoreGraphicsPDFEngine)
        let pixels = try draw(bitmap.makeDrawableElement(at: .zero).commands(.standalone), width: 10, height: 10, engine: engine)

        #expect(pixels.color(x: 5, y: 5) == [255, 0, 0])
    }

    @Test("An element's transform doesn't leak into the next one") func transformIsolation() throws {
        let block = PDFBlock(elements: [
            PDFDrawableElement(relativeFrame: .zero, commands: [.translate(x: 10, y: 0)]),
            .rect(frame: CGRect(x: 0, y: 0, width: 10, height: 10), fillColor: .red),
        ])
        let pixels = try draw(block.commands(at: .zero), width: 20, height: 10)

        #expect(pixels.color(x: 5, y: 5) == [255, 0, 0])
        #expect(pixels.color(x: 15, y: 5) == [0, 0, 0])
    }


    //-------------------
    // MARK: Conversions
    //-------------------

    @Test("System fonts keep their weight, other fonts their name") func fonts() throws {
        #expect(PDFFont(UIFont.systemFont(ofSize: 10, weight: .bold)) == .system(size: 10, weight: .bold))
        #expect(PDFFont(UIFont.systemFont(ofSize: 10)) == .system(size: 10))

        let courier = try #require(UIFont(name: "Courier", size: 9))
        #expect(PDFFont(courier) == .named("Courier", size: 9))
        #expect(PDFFont.named("Courier", size: 9).uiFont.fontName == "Courier")
        #expect(PDFFont.named("NoSuchFont", size: 9).uiFont.pointSize == 9)
    }

    @Test("Italic fonts keep their slant, both ways") func italicFonts() throws {
        let italic = try #require(UIFont.systemFont(ofSize: 10, weight: .bold).fontDescriptor.withSymbolicTraits([.traitBold, .traitItalic]))
        #expect(PDFFont(UIFont(descriptor: italic, size: 10)).isItalic)
        #expect(!PDFFont(UIFont.systemFont(ofSize: 10)).isItalic)

        #expect(PDFFont.system(size: 10, italic: true).uiFont.fontDescriptor.symbolicTraits.contains(.traitItalic))
        #expect(!PDFFont.system(size: 10).uiFont.fontDescriptor.symbolicTraits.contains(.traitItalic))
        #expect(PDFFont.named("Courier", size: 9).italic().uiFont.fontName == "Courier-Oblique")
        #expect(PDFFont.system(size: 10, italic: true).withSize(12).isItalic)
    }

    @Test("Colors keep their components") func colors() {
        #expect(PDFColor(UIColor.red) == .red)
        #expect(PDFColor(UIColor(white: 0.5, alpha: 0.2)) == PDFColor(white: 0.5, alpha: 0.2))
        #expect(PDFColor(hex: 0x1100F2) == PDFColor(red: 17 / 255, green: 0, blue: 242 / 255))
    }

    @Test("An attributed string keeps its runs' fonts, colors and strikethroughs") func attributedString() {
        var string = AttributedString(string: "Camera", font: .boldSystemFont(ofSize: 8))
        string += AttributedString(string: " · lens", font: .systemFont(ofSize: 8), color: .red, strikethrough: true)
        let text = PDFText(string)

        #expect(text.runs.map(\.string) == ["Camera", " · lens"])
        #expect(text.runs.map(\.color) == [.black, .red])
        #expect(text.runs.map(\.isStruckThrough) == [false, true])
        // UIKit's bold system font is the system font's semibold.
        #expect(text.runs[0].font == .system(size: 8, weight: .semibold))
    }


    //---------------
    // MARK: Helpers
    //---------------

    struct Pixels {
        let bytes: [UInt8]
        let width: Int

        /// The RGB color at a point, y going down.
        func color(x: Int, y: Int) -> [UInt8] {
            let index = (y * width + x) * 4
            return Array(bytes[index..<index + 3])
        }
    }

    /// Plays commands on a black bitmap, flipped like a PDF page (y going down).
    private func draw(_ commands: [PDFDrawingCommand], width: Int, height: Int, engine: CoreGraphicsPDFEngine? = nil) throws -> Pixels {
        let engine = engine ?? self.engine
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        try bytes.withUnsafeMutableBytes { buffer in
            let context = try #require(CGContext(
                data: buffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.setFillColor(UIColor.black.cgColor)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 1, y: -1)
            for command in commands {
                engine.play(command, in: context)
            }
        }
        return Pixels(bytes: bytes, width: width)
    }
}

#endif
