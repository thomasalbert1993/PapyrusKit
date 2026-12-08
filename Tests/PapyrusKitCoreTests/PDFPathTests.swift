import Foundation
import Testing
@testable import PapyrusKitCore

struct PDFPathTests {

    @Test("Absolute moves, lines and closes") func absolute() throws {
        let path = try PDFPath(svgPathData: "M10,10 L20,10 L20,20 Z")

        #expect(path.elements == [
            .move(to: CGPoint(x: 10, y: 10)),
            .line(to: CGPoint(x: 20, y: 10)),
            .line(to: CGPoint(x: 20, y: 20)),
            .close,
        ])
    }

    @Test("Relative commands start from the current point, and a close goes back to the subpath's start") func relative() throws {
        let path = try PDFPath(svgPathData: "m10 10 h5 v5 z l1 1")

        #expect(path.elements == [
            .move(to: CGPoint(x: 10, y: 10)),
            .line(to: CGPoint(x: 15, y: 10)),
            .line(to: CGPoint(x: 15, y: 15)),
            .close,
            .line(to: CGPoint(x: 11, y: 11)),
        ])
    }

    @Test("Numbers after a command's repeat it, a move's as lines") func implicitRepeats() throws {
        let path = try PDFPath(svgPathData: "M0,0 10,0 10,10 l-5,0 0,-5")

        #expect(path.elements == [
            .move(to: CGPoint(x: 0, y: 0)),
            .line(to: CGPoint(x: 10, y: 0)),
            .line(to: CGPoint(x: 10, y: 10)),
            .line(to: CGPoint(x: 5, y: 10)),
            .line(to: CGPoint(x: 5, y: 5)),
        ])
    }

    @Test("Numbers run together when a sign or a second decimal point starts the next") func compactNumbers() throws {
        let path = try PDFPath(svgPathData: "M9.8,29c-.2.1-.4.2-.5.2")

        let expected = PDFPath.Element.curve(
            to: CGPoint(x: 9.3, y: 29.2),
            control1: CGPoint(x: 9.6, y: 29.1),
            control2: CGPoint(x: 9.4, y: 29.2)
        )
        guard case .curve(let to, let control1, let control2) = path.elements.last,
              case .curve(let expectedTo, let expectedControl1, let expectedControl2) = expected
        else {
            Issue.record("no curve in \(path.elements)")
            return
        }
        #expect(isClose(to, expectedTo) && isClose(control1, expectedControl1) && isClose(control2, expectedControl2))
    }

    @Test("A smooth curve reflects the previous curve's second control point") func smoothCurves() throws {
        let path = try PDFPath(svgPathData: "M0,0 C0,10 10,10 10,0 S20,-10 20,0 Q25,5 30,0 T40,0")

        #expect(path.elements[2] == .curve(to: CGPoint(x: 20, y: 0), control1: CGPoint(x: 10, y: -10), control2: CGPoint(x: 20, y: -10)))
        #expect(path.elements[4] == .quadCurve(to: CGPoint(x: 40, y: 0), control: CGPoint(x: 35, y: -5)))
    }

    @Test("A smooth curve after no curve starts at the current point") func smoothCurveAlone() throws {
        let path = try PDFPath(svgPathData: "M5,5 S10,10 20,5")

        #expect(path.elements[1] == .curve(to: CGPoint(x: 20, y: 5), control1: CGPoint(x: 5, y: 5), control2: CGPoint(x: 10, y: 10)))
    }

    @Test("Arcs aren't supported, and malformed data throws") func errors() {
        #expect(throws: PDFPath.SVGPathDataError.unsupportedCommand("A")) { try PDFPath(svgPathData: "M0,0 A5,5 0 0 1 10,10") }
        #expect(throws: PDFPath.SVGPathDataError.missingNumbers(command: "L")) { try PDFPath(svgPathData: "M0,0 L5") }
        #expect(throws: PDFPath.SVGPathDataError.missingCommand) { try PDFPath(svgPathData: "5,5") }
        #expect(throws: PDFPath.SVGPathDataError.unexpectedCharacter("#")) { try PDFPath(svgPathData: "M0,0 L#") }
    }

    @Test("A rounded rectangle without a radius is a plain one") func roundedRectWithoutRadius() {
        let rect = CGRect(x: 0, y: 0, width: 10, height: 10)

        #expect(PDFPath.roundedRect(rect, cornerRadius: 0) == .rect(rect))
        #expect(PDFPath.roundedRect(rect, cornerRadius: 2).elements == [.roundedRect(rect, cornerRadius: 2)])
    }
}
