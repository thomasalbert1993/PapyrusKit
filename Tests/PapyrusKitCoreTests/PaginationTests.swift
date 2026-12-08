import Foundation
import Testing
@testable import PapyrusKitCore

struct PaginationTests {

    /// Collects the widths the template is asked for.
    final class Recorder: @unchecked Sendable {
        var widths: [CGFloat] = []
    }

    /// Blocks of the given heights, each holding one element.
    struct BlocksTemplate: PDFTemplate {
        let heights: [CGFloat]
        var recorder = Recorder()

        func renderBlocks(maxWidth: CGFloat, renderer: PDFRenderer) throws -> [PDFBlock] {
            recorder.widths.append(maxWidth)
            return heights.map { height in
                PDFBlock(elements: [PDFDrawableElement(relativeFrame: CGRect(x: 0, y: 0, width: maxWidth, height: height), commands: [])])
            }
        }
    }

    private let layout = PDFLayout.default
    private var content: CGRect { layout.contentFrame }

    private func layOut(_ sections: [PDFSection], configure: (PDFRenderer) -> Void = { _ in }) throws -> PDFLaidOutDocument {
        let renderer = PDFRenderer(testLayout: layout)
        renderer.sections = sections
        configure(renderer)
        return try renderer.layOut()
    }


    //---------------
    // MARK: Columns
    //---------------

    @Test("Columns share the content width, with the spacing between them") func columnsWidth() throws {
        let recorder = Recorder()
        let spacing: CGFloat = 20
        let document = try layOut([
            PDFSection(template: BlocksTemplate(heights: [content.height * 0.6, content.height * 0.6], recorder: recorder), columns: 2, columnsSpacing: spacing),
        ])

        let width = (content.width - spacing) / 2
        let widths = recorder.widths
        #expect(widths.count == 1 && abs(widths[0] - width) < 0.001, "columns \(widths) wide, expected \(width)")

        let origins = document.elementOrigins.map(\.origin)
        #expect(origins.count == 2)
        #expect(isClose(origins[0], content.origin))
        #expect(isClose(origins[1], CGPoint(x: content.minX + width + spacing, y: content.minY)), "second column at \(origins[1])")
    }

    @Test("A section after a multi-column one starts below its tallest column, at the left edge") func afterColumns() throws {
        let height = content.height
        let document = try layOut([
            // The first column holds the two first blocks, the second one the third.
            PDFSection(template: BlocksTemplate(heights: [height * 0.5, height * 0.4, height * 0.3]), columns: 2),
            PDFSection(template: BlocksTemplate(heights: [50])),
        ])

        let origins = document.elementOrigins
        #expect(origins.count == 4)
        #expect(origins.map(\.page) == [0, 0, 0, 0])
        #expect(isClose(origins[3].origin, CGPoint(x: content.minX, y: content.minY + height * 0.9)), "next section at \(origins[3].origin)")
    }


    //--------------------
    // MARK: Blank pages
    //--------------------

    @Test("A block taller than a page opens no blank page before it") func oversizedFirstBlock() throws {
        let document = try layOut([PDFSection(template: BlocksTemplate(heights: [content.height * 1.5]))])

        #expect(document.elementOrigins.map(\.page) == [0])
        #expect(document.pages.count == 1)
    }

    @Test("A block taller than a page goes to the next page, and only there") func oversizedNextBlock() throws {
        let document = try layOut([PDFSection(template: BlocksTemplate(heights: [100, content.height * 1.5, 50]))])

        #expect(document.elementOrigins.map(\.page) == [0, 1, 2])
        #expect(document.pages.count == 3)
    }

    @Test("A new-page section after an empty one opens no blank page") func newPageAfterEmptySection() throws {
        let document = try layOut([
            PDFSection(template: BlocksTemplate(heights: [])),
            PDFSection(template: BlocksTemplate(heights: [100]), position: .newPage),
        ])

        #expect(document.elementOrigins.map(\.page) == [0])
        #expect(document.pages.count == 1)
    }


    //------------------------
    // MARK: Last-page footer
    //------------------------

    @Test("A last-page footer leaves the earlier pages their full height") func lastPageFooterRoom() throws {
        let half = content.height * 0.48
        let document = try layOut([PDFSection(template: BlocksTemplate(heights: [half, half, half, half, 50]))]) { renderer in
            renderer.footerStyle = .lastPage(height: 100) { _, _ in PDFBlock(elements: []) }
        }

        #expect(document.elementOrigins.map(\.page) == [0, 0, 1, 1, 2])
    }

    @Test("A last-page footer moves the content it would cover to a new page") func lastPageFooterOverlap() throws {
        let half = content.height * 0.48
        let document = try layOut([PDFSection(template: BlocksTemplate(heights: [half, half]))]) { renderer in
            renderer.footerStyle = .lastPage(height: 100) { _, _ in PDFBlock(elements: []) }
        }

        let origins = document.elementOrigins
        #expect(origins.map(\.page) == [0, 1])
        let lastBottom = try #require(origins.last).origin.y + half
        #expect(lastBottom <= content.maxY - 100)
    }


    //----------------------
    // MARK: Laid out pages
    //----------------------

    @Test("The document has the layout's page size and the renderer's metadata") func pageSizeAndMetadata() throws {
        let document = try layOut([]) { renderer in
            renderer.authorName = "Jane Doe"
            renderer.website = "https://example.com"
        }

        #expect(document.pageSize == layout.bounds.size)
        #expect(document.metadata == .init(author: "Jane Doe", creator: "https://example.com"))
    }

    @Test("Each element's commands are moved to its place, between a save and a restore") func elementCommandsAreIsolated() throws {
        let fill = PDFDrawingCommand.fill(.rect(CGRect(x: 0, y: 0, width: 10, height: 10)), color: .red)
        let block = PDFBlock(
            elements: [
                PDFDrawableElement(relativeFrame: CGRect(x: 0, y: 0, width: 10, height: 10), commands: [fill]),
                PDFDrawableElement(relativeFrame: CGRect(x: 10, y: 0, width: 10, height: 10), commands: [.rotate(radians: 1)]),
            ],
            margins: .init(top: 5, left: 3)
        )

        #expect(block.commands(at: CGPoint(x: 100, y: 200)) == [
            .saveState, .translate(x: 103, y: 205), fill, .restoreState,
            .saveState, .translate(x: 103, y: 205), .rotate(radians: 1), .restoreState,
        ])
    }

    @Test("The watermark is a rotated, bordered text, isolated from the page's other commands") func watermark() throws {
        let document = try layOut([]) { renderer in
            renderer.watermark = "PREVIEW"
            renderer.sections = [PDFSection(template: BlocksTemplate(heights: [10]))]
        }

        // Drawn first, under the content, and restored before it.
        let commands = try #require(document.pages.first).commands
        let restore = try #require(commands.firstIndex(of: .restoreState))
        let watermark = commands[...restore]
        #expect(watermark.first == .saveState)
        #expect(watermark.contains(.rotate(radians: -.pi / 4)))
        #expect(document.elementOrigins.count == 2) // the watermark's opening save + translate, the block's
        #expect(commands.contains { if case .text(let text, _) = $0 { text.string == "PREVIEW" } else { false } })
        #expect(commands.contains { if case .stroke = $0 { true } else { false } })
    }


    //-------------------
    // MARK: Concurrency
    //-------------------

    /// A model object, not `Sendable`, like a SwiftData or Core Data one.
    final class Invoice {
        var lines = ["Design", "Development"]
    }

    /// A template reading its content from the model object it holds.
    struct InvoiceTemplate: PDFTemplate {
        let invoice: Invoice

        func renderBlocks(maxWidth: CGFloat, renderer: PDFRenderer) throws -> [PDFBlock] {
            invoice.lines.map { line in
                PDFBlock(elements: [PDFTextBox(text: .init(line, font: .system(size: 12)), maxWidth: maxWidth, measurer: renderer.engine).makeDrawableElement(at: .zero)])
            }
        }
    }

    @Test("A template can hold a non-Sendable model, and closures capture mutable state") func nonSendableContent() throws {
        var headerCount = 0
        let document = try layOut([PDFSection(template: InvoiceTemplate(invoice: Invoice()))]) { renderer in
            renderer.headerStyle = .allPages(height: 20) { _, _ in
                headerCount += 1
                return PDFBlock(elements: [])
            }
        }

        #expect(document.pages.count == 1)
        #expect(headerCount == 1)
    }

    @Test("A renderer built in a background task lays out there") func laysOutInBackgroundTask() async throws {
        let layout = layout
        let document = try await Task.detached {
            let renderer = PDFRenderer(testLayout: layout)
            renderer.sections = [PDFSection(template: InvoiceTemplate(invoice: Invoice()))]
            return try renderer.layOut()
        }.value

        #expect(document.pages.count == 1)
    }
}
