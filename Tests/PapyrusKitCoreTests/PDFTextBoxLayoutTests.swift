import Foundation
import Testing
@testable import PapyrusKitCore

/// The box's layout, with fixed-pitch metrics: at 10 points, a character is 5 wide and a
/// line 12 tall.
struct PDFTextBoxLayoutTests {

    private let measurer = PDFFixedPitchTextMeasurer()
    private let font = PDFFont.system(size: 10)

    @Test("A box is as large as its text plus its padding") func sizeIsTextPlusPadding() {
        let box = PDFTextBox(text: .init("Hello", font: font), padding: .init(width: 4, height: 2), measurer: measurer)

        #expect(box.outputSize == CGSize(width: 33, height: 16))
    }

    @Test("A text wider than the box wraps, and the box fits the lines") func wrapsInMaxWidth() {
        let box = PDFTextBox(text: .init("aaa bbb", font: font), maxWidth: 30, measurer: measurer)

        #expect(box.outputSize == CGSize(width: 15, height: 24))
    }

    @Test("A fixed width is the box's, the text laid out in it less the padding") func fixedWidth() throws {
        let box = PDFTextBox(text: .init("aaa", font: font), fixedWidth: 100, alignment: .center, padding: .init(width: 10, height: 0), measurer: measurer)

        #expect(box.outputSize.width == 100)
        let frame = try #require(textFrame(of: box, at: .zero))
        #expect(frame.width == 80)
    }

    @Test("A fixed-height box centers its text whatever its padding", arguments: [CGFloat(0), 5])
    func fixedHeightCentersText(verticalPadding: CGFloat) throws {
        let box = PDFTextBox(text: .init("Hi", font: font), fixedHeight: 40, padding: .init(width: 0, height: verticalPadding), measurer: measurer)

        let frame = try #require(textFrame(of: box, at: .zero))
        #expect(frame.midY == 20)
    }

    @Test("The background and the border come before the text, in a rounded rectangle") func boxCommands() throws {
        let box = PDFTextBox(
            text: .init("Hi", font: font),
            backgroundColor: .gray,
            borderColor: .red,
            borderThickness: 0.5,
            cornerRadius: 3,
            padding: .init(width: 2, height: 1),
            measurer: measurer
        )

        let commands = box.commands(at: CGPoint(x: 10, y: 20))
        #expect(commands.count == 2)
        #expect(commands.first == .fillAndStroke(
            .roundedRect(CGRect(x: 10, y: 20, width: 14, height: 14), cornerRadius: 3),
            fill: .gray,
            stroke: .init(color: .red, width: 0.5)
        ))
        #expect(try #require(textFrame(of: box, at: CGPoint(x: 10, y: 20))) == CGRect(x: 12, y: 21, width: 10, height: 12))
    }

    @Test("The text carries the box's alignment and line height") func paragraphStyle() throws {
        let box = PDFTextBox(text: .init("Hi", font: font), lineHeight: 20, alignment: .right, measurer: measurer)

        #expect(box.text.alignment == .right)
        #expect(box.text.lineHeight == 20)
        #expect(box.outputSize.height == 20)
    }

    @Test("An empty box draws no text") func emptyText() {
        let box = PDFTextBox(text: .init("", font: font), borderThickness: 1, measurer: measurer)

        #expect(box.commands(at: .zero).count == 1)
        #expect(box.lastGlyphBottomRightPosition(whenDrawingAt: CGPoint(x: 3, y: 4)) == CGPoint(x: 3, y: 4))
    }

    @Test("The last glyph's corner is on the last line, in page coordinates") func lastGlyph() {
        let box = PDFTextBox(text: .init("aaa bbb", font: font), maxWidth: 34, padding: .init(width: 2, height: 3), measurer: measurer)

        #expect(box.lastGlyphBottomRightPosition(whenDrawingAt: CGPoint(x: 10, y: 20)) == CGPoint(x: 27, y: 47))
    }

    @Test("A multi-run text keeps its runs") func runs() throws {
        let text = PDFText("Camera", font: .system(size: 10, weight: .bold)) + PDFText(" · lens", font: font, color: .gray, strikethrough: true)
        let box = PDFTextBox(text: text, measurer: measurer)

        #expect(box.text.runs.count == 2)
        #expect(box.text.runs[1].isStruckThrough)
        #expect(box.text.string == "Camera · lens")
        #expect(box.outputSize.width == 65)
    }


    //---------------
    // MARK: Helpers
    //---------------

    private func textFrame(of box: PDFTextBox, at origin: CGPoint) -> CGRect? {
        box.commands(at: origin).lazy.compactMap { command -> CGRect? in
            if case .text(_, let frame) = command { frame } else { nil }
        }.first
    }
}

struct PDFFixedPitchTextMeasurerTests {

    private let measurer = PDFFixedPitchTextMeasurer()
    private let font = PDFFont.system(size: 10)

    @Test("Lines break at spaces and line feeds") func lineBreaks() {
        #expect(measurer.measure(.init("aa bb cc", font: font), width: 30).size == CGSize(width: 25, height: 24))
        #expect(measurer.measure(.init("aa\nbb", font: font), width: nil).size == CGSize(width: 10, height: 24))
    }

    @Test("A word wider than the box stays on its line") func longWord() {
        #expect(measurer.measure(.init("aaaaaaaa", font: font), width: 20).size == CGSize(width: 40, height: 12))
    }

    @Test("The last glyph follows the alignment") func alignedLastGlyph() {
        var text = PDFText("aa", font: font)
        text.alignment = .center
        #expect(measurer.measure(text, width: 30).lastGlyphBottomRight == CGPoint(x: 20, y: 12))
        text.alignment = .right
        #expect(measurer.measure(text, width: 30).lastGlyphBottomRight == CGPoint(x: 30, y: 12))
    }
}
