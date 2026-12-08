import Foundation
import Testing
@testable import PapyrusKitCore

struct PDFPathArcTests {

    @Test("A half circle is two quarter-turn curves, over the top when it sweeps clockwise") func halfCircle() throws {
        let path = try PDFPath(svgPathData: "M0,0 A10,10 0 0 1 20,0")

        #expect(path.elements.count == 3)
        guard case .curve(let middle, _, _) = path.elements[1], case .curve(let end, _, _) = path.elements[2] else {
            Issue.record("no curves in \(path.elements)")
            return
        }
        #expect(isClose(middle, CGPoint(x: 10, y: -10)), "\(middle)")
        #expect(end == CGPoint(x: 20, y: 0))
    }

    @Test("Without the sweep, the arc goes under") func counterClockwise() throws {
        let path = try PDFPath(svgPathData: "M0,0 A10,10 0 0 0 20,0")

        guard case .curve(let middle, _, _) = path.elements[1] else {
            Issue.record("no curve in \(path.elements)")
            return
        }
        #expect(isClose(middle, CGPoint(x: 10, y: 10)), "\(middle)")
    }

    @Test("Radii too small to join the ends grow until they do") func smallRadii() throws {
        let small = try PDFPath(svgPathData: "M0,0 A1,1 0 0 1 20,0")
        let fitting = try PDFPath(svgPathData: "M0,0 A10,10 0 0 1 20,0")

        #expect(small.elements.count == fitting.elements.count)
        guard case .curve(let a, _, _) = small.elements[1], case .curve(let b, _, _) = fitting.elements[1] else {
            Issue.record("no curves")
            return
        }
        #expect(isClose(a, b))
    }

    @Test("Flags need no separator, and a relative arc starts from the current point") func compactFlags() throws {
        let path = try PDFPath(svgPathData: "M5,5 a10,10 0 0120,0")

        guard case .curve(let end, _, _) = path.elements.last else {
            Issue.record("no curve in \(path.elements)")
            return
        }
        #expect(end == CGPoint(x: 25, y: 5))
    }

    @Test("A zero radius draws a line, joined ends nothing") func degenerateArcs() throws {
        #expect(try PDFPath(svgPathData: "M0,0 A0,5 0 0 1 10,0").elements == [.move(to: .zero), .line(to: CGPoint(x: 10, y: 0))])
        #expect(try PDFPath(svgPathData: "M0,0 A5,5 0 0 1 0,0").elements == [.move(to: .zero)])
    }
}

struct PDFSVGDocumentTests {

    @Test("The paths are filled in black by default, a class of the style sheet colors one") func pathsAndClasses() throws {
        let document = try PDFSVGDocument(svg: """
            <?xml version="1.0" encoding="UTF-8"?>
            <!-- Generator: a design tool -->
            <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 20 10">
              <defs><style>.dot{fill:#1100f2;}</style></defs>
              <path d="M0,0 h10 v10 z"/>
              <path class="dot" d="M10,0 h10 v10 z"/>
            </svg>
            """)

        #expect(document.viewBox == CGRect(x: 0, y: 0, width: 20, height: 10))
        #expect(document.aspectRatio == 2)
        #expect(document.shapes.map(\.color) == [.black, PDFColor(hex: 0x1100F2)])
    }

    @Test("The style attribute beats the classes, which beat the fill attribute") func precedence() throws {
        let document = try PDFSVGDocument(svg: """
            <svg viewBox="0 0 10 10">
              <style>.red{fill:#f00}</style>
              <rect class="red" fill="#0f0" width="1" height="1"/>
              <rect class="red" style="fill: #00f" width="1" height="1"/>
              <rect fill="white" width="1" height="1"/>
            </svg>
            """)

        #expect(document.shapes.map(\.color) == [.red, .blue, .white])
    }

    @Test("Groups give their fill and transforms to their content, in order") func groups() throws {
        let document = try PDFSVGDocument(svg: """
            <svg viewBox="0 0 10 10">
              <g fill="#ffffff" transform="translate(1 2)">
                <circle cx="5" cy="5" r="2" transform="scale(2)"/>
              </g>
              <ellipse cx="5" cy="5" rx="2" ry="1"/>
            </svg>
            """)

        #expect(document.shapes.count == 2)
        #expect(document.shapes[0].color == .white)
        #expect(document.shapes[0].transforms == [.translate(x: 1, y: 2), .scale(x: 2, y: 2)])
        #expect(document.shapes[0].path == .ellipse(in: CGRect(x: 3, y: 3, width: 4, height: 4)))
        #expect(document.shapes[1].color == .black)
        #expect(document.shapes[1].transforms.isEmpty)
    }

    @Test("Unfilled shapes, the definitions and the other elements draw nothing") func skipped() throws {
        let document = try PDFSVGDocument(svg: """
            <svg width="10px" height="10px">
              <defs><path id="hidden" d="M0,0 h1 v1 z"/></defs>
              <path fill="none" d="M0,0 h1 v1 z"/>
              <text x="0" y="0">Hello</text>
              <polygon points="0,0 1,0 1,1" fill-opacity="0.5"/>
            </svg>
            """)

        #expect(document.viewBox == CGRect(x: 0, y: 0, width: 10, height: 10))
        #expect(document.shapes.count == 1)
        #expect(document.shapes[0].color == PDFColor.black.withAlpha(0.5))
    }

    @Test("The image is scaled to fit its frame, centered, its shapes' transforms isolated") func commands() throws {
        let document = PDFSVGDocument(viewBox: CGRect(x: 0, y: 0, width: 20, height: 10), shapes: [
            .init(path: .rect(CGRect(x: 0, y: 0, width: 1, height: 1)), color: .red),
            .init(path: .rect(CGRect(x: 0, y: 0, width: 1, height: 1)), color: .red, transforms: [.translate(x: 1, y: 0)]),
        ])
        let square = PDFPath.rect(CGRect(x: 0, y: 0, width: 1, height: 1))

        #expect(document.commands(in: CGRect(x: 0, y: 0, width: 40, height: 40)) == [
            .saveState, .translate(x: 0, y: 10), .scale(x: 2, y: 2), .translate(x: 0, y: 0),
            .fill(square, color: .red),
            .saveState, .translate(x: 1, y: 0), .fill(square, color: .red), .restoreState,
            .restoreState,
        ])
    }

    @Test("What the reader can't draw faithfully throws") func errors() {
        #expect(throws: PDFSVGDocument.ReadingError.missingViewBox) { try PDFSVGDocument(svg: "<svg><path d='M0,0'/></svg>") }
        #expect(throws: PDFSVGDocument.ReadingError.unsupportedTransform("matrix(1 0 0 1 0 0)")) {
            try PDFSVGDocument(svg: "<svg viewBox='0 0 1 1'><path transform='matrix(1 0 0 1 0 0)' d='M0,0'/></svg>")
        }
        #expect(throws: PDFSVGDocument.ReadingError.unsupportedColor("url(#gradient)")) {
            try PDFSVGDocument(svg: "<svg viewBox='0 0 1 1'><path fill='url(#gradient)' d='M0,0'/></svg>")
        }
        #expect(throws: PDFSVGDocument.ReadingError.pathData(.missingNumbers(command: "L"))) {
            try PDFSVGDocument(svg: "<svg viewBox='0 0 1 1'><path d='M0,0 L5'/></svg>")
        }
    }
}
