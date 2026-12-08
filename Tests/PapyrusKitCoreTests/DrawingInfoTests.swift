import Foundation
import Testing
@testable import PapyrusKitCore

struct DrawingInfoTests {

    /// Collects what each element is told at drawing time.
    final class Recorder: @unchecked Sendable {
        var infos: [PDFDrawableElement.DrawingInfo] = []
    }

    /// `count` blocks of a given height, each recording its drawing info.
    struct RecordingTemplate: PDFTemplate {
        let count: Int
        let height: CGFloat
        let recorder: Recorder

        func renderBlocks(maxWidth: CGFloat, renderer: PDFRenderer) throws -> [PDFBlock] {
            (0..<count).map { _ in
                PDFBlock(elements: [
                    PDFDrawableElement(relativeFrame: CGRect(x: 0, y: 0, width: maxWidth, height: height)) { info in
                        recorder.infos.append(info)
                        return []
                    }
                ])
            }
        }
    }

    @Test("Elements learn their page and whether their block opens or closes it") func elementsLearnTheirPlace() throws {
        let layout = PDFLayout.default
        let recorder = Recorder()
        let renderer = PDFRenderer(testLayout: layout)
        // Two blocks fill a page, the third goes to the next.
        renderer.sections = [PDFSection(template: RecordingTemplate(count: 3, height: layout.contentFrame.height / 2 - 1, recorder: recorder))]
        _ = try renderer.layOut()

        #expect(recorder.infos.map(\.page) == [0, 0, 1])
        #expect(recorder.infos.map(\.pageCount) == [2, 2, 2])
        #expect(recorder.infos.map(\.isFirstBlockOnPage) == [true, false, true])
        #expect(recorder.infos.map(\.isLastBlockOnPage) == [false, true, true])
    }

    @Test("An element's commands can depend on where it lands") func commandsDependOnPlace() throws {
        let element = PDFDrawableElement(relativeFrame: CGRect(x: 0, y: 0, width: 10, height: 10)) { info in
            info.isLastBlockOnPage ? [.rotate(radians: 1)] : []
        }
        let block = PDFBlock(elements: [element])
        let last = PDFDrawableElement.DrawingInfo(page: 0, pageCount: 1, isFirstBlockOnPage: false, isLastBlockOnPage: true)
        let notLast = PDFDrawableElement.DrawingInfo(page: 0, pageCount: 1, isFirstBlockOnPage: true, isLastBlockOnPage: false)

        #expect(block.commands(at: .zero, info: last).contains(.rotate(radians: 1)))
        #expect(!block.commands(at: .zero, info: notLast).contains(.rotate(radians: 1)))
    }

    @Test("Header and footer elements learn their page") func headerAndFooterLearnTheirPage() throws {
        let layout = PDFLayout.default
        let headers = Recorder(), footers = Recorder()
        let renderer = PDFRenderer(testLayout: layout)
        renderer.headerStyle = .allPages(height: 20) { _, frame in
            PDFBlock(elements: [PDFDrawableElement(relativeFrame: CGRect(origin: .zero, size: frame.size)) { info in headers.infos.append(info); return [] }])
        }
        renderer.footerStyle = .lastPage(height: 20) { _, frame in
            PDFBlock(elements: [PDFDrawableElement(relativeFrame: CGRect(origin: .zero, size: frame.size)) { info in footers.infos.append(info); return [] }])
        }
        renderer.sections = [PDFSection(template: RecordingTemplate(count: 2, height: layout.contentFrame.height - 60, recorder: Recorder()))]
        _ = try renderer.layOut()

        #expect(headers.infos.map(\.page) == [0, 1])
        #expect(headers.infos.map(\.pageCount) == [2, 2])
        #expect(footers.infos.map(\.page) == [1])
    }
}
