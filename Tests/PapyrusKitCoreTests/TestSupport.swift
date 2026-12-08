import Foundation
@testable import PapyrusKitCore

/// An engine measuring with fixed-pitch metrics and drawing nothing: the layout's commands
/// are what the tests check.
struct TestEngine: PDFRenderingEngine {

    let measurer = PDFFixedPitchTextMeasurer()

    func measure(_ text: PDFText, width: CGFloat?) -> PDFTextMetrics {
        measurer.measure(text, width: width)
    }

    func render(_ document: PDFLaidOutDocument) throws -> Data {
        Data()
    }
}

extension PDFRenderer {

    /// A renderer with the test engine.
    convenience init(testLayout layout: PDFLayout = .default) {
        self.init(layout: layout, engine: TestEngine())
    }
}

extension PDFLaidOutDocument {

    /// Where each element landed, page by page: the translation opening its commands.
    var elementOrigins: [(page: Int, origin: CGPoint)] {
        pages.enumerated().flatMap { page, content in
            zip(content.commands, content.commands.dropFirst()).compactMap { command, next in
                guard command == .saveState, case .translate(let x, let y) = next else { return nil }
                return (page, CGPoint(x: x, y: y))
            }
        }
    }
}

/// Whether two points are the same, give or take rounding.
func isClose(_ a: CGPoint, _ b: CGPoint) -> Bool {
    abs(a.x - b.x) < 0.001 && abs(a.y - b.y) < 0.001
}
