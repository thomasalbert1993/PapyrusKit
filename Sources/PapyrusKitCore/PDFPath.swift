import Foundation

/// A vector path: lines, curves and shapes, filled with the nonzero winding rule.
///
/// Build it element by element, from a shape, or from SVG path data:
///
/// ```swift
/// var arrow = PDFPath()
/// arrow.move(to: .init(x: 0, y: 0))
/// arrow.addLine(to: .init(x: 10, y: 5))
/// arrow.addLine(to: .init(x: 0, y: 10))
/// arrow.close()
///
/// let logo = try PDFPath(svgPathData: "M20.4,0C9.1,0,0,9.1,0,20.4Z")
/// ```
///
public struct PDFPath: Equatable, Sendable {

    /// A path element.
    ///
    /// The shapes (`rect`, `roundedRect`, `ellipse`) are closed subpaths of their own:
    /// engines draw them with their platform's shape, so they look the same as elsewhere
    /// on that platform.
    public enum Element: Equatable, Sendable {
        /// Starts a subpath.
        case move(to: CGPoint)
        /// A straight line from the current point.
        case line(to: CGPoint)
        /// A quadratic Bézier curve from the current point.
        case quadCurve(to: CGPoint, control: CGPoint)
        /// A cubic Bézier curve from the current point.
        case curve(to: CGPoint, control1: CGPoint, control2: CGPoint)
        /// Closes the subpath with a line back to its start.
        case close
        /// A rectangle.
        case rect(CGRect)
        /// A rectangle with rounded corners.
        case roundedRect(CGRect, cornerRadius: CGFloat)
        /// An ellipse inscribed in a rectangle.
        case ellipse(in: CGRect)
    }

    /// The elements, in drawing order.
    public var elements: [Element]

    /// Creates a path from its elements.
    ///
    /// - Parameter elements: The elements, in drawing order.
    public init(_ elements: [Element] = []) {
        self.elements = elements
    }

    /// Whether the path draws nothing.
    public var isEmpty: Bool {
        elements.isEmpty
    }


    //------------------
    // MARK: Building
    //------------------

    /// Starts a subpath.
    public mutating func move(to point: CGPoint) {
        elements.append(.move(to: point))
    }

    /// Adds a straight line from the current point.
    public mutating func addLine(to point: CGPoint) {
        elements.append(.line(to: point))
    }

    /// Adds a quadratic Bézier curve from the current point.
    public mutating func addQuadCurve(to point: CGPoint, control: CGPoint) {
        elements.append(.quadCurve(to: point, control: control))
    }

    /// Adds a cubic Bézier curve from the current point.
    public mutating func addCurve(to point: CGPoint, control1: CGPoint, control2: CGPoint) {
        elements.append(.curve(to: point, control1: control1, control2: control2))
    }

    /// Closes the subpath.
    public mutating func close() {
        elements.append(.close)
    }

    /// Adds the elements of another path.
    public mutating func append(_ path: PDFPath) {
        elements += path.elements
    }


    //----------------
    // MARK: Shapes
    //----------------

    /// A straight line.
    ///
    /// - Parameter start: The start point.
    /// - Parameter end: The end point.
    ///
    /// - Returns: The path.
    public static func line(from start: CGPoint, to end: CGPoint) -> PDFPath {
        .init([.move(to: start), .line(to: end)])
    }

    /// A rectangle.
    ///
    /// - Parameter rect: The rectangle.
    ///
    /// - Returns: The path.
    public static func rect(_ rect: CGRect) -> PDFPath {
        .init([.rect(rect)])
    }

    /// A rectangle with rounded corners, a plain one when the radius is zero.
    ///
    /// - Parameter rect: The rectangle.
    /// - Parameter cornerRadius: The corner radius.
    ///
    /// - Returns: The path.
    public static func roundedRect(_ rect: CGRect, cornerRadius: CGFloat) -> PDFPath {
        cornerRadius > 0 ? .init([.roundedRect(rect, cornerRadius: cornerRadius)]) : .rect(rect)
    }

    /// An ellipse.
    ///
    /// - Parameter rect: The rectangle the ellipse is inscribed in.
    ///
    /// - Returns: The path.
    public static func ellipse(in rect: CGRect) -> PDFPath {
        .init([.ellipse(in: rect)])
    }
}


//-----------------------
// MARK: SVG Path Data
//-----------------------

extension PDFPath {

    /// Why SVG path data can't be read.
    public enum SVGPathDataError: Error, Equatable {
        /// A command the parser doesn't support.
        case unsupportedCommand(Character)
        /// A character that is neither a command nor a number.
        case unexpectedCharacter(Character)
        /// A command missing some of its numbers.
        case missingNumbers(command: Character)
        /// Numbers before any command.
        case missingCommand
    }

    /// Creates a path from the data of an SVG `<path>` element (its `d` attribute).
    ///
    /// Every command is supported, absolute and relative: the moves (`M`), the lines (`L`,
    /// `H`, `V`), the cubic (`C`, `S`) and quadratic (`Q`, `T`) curves, the elliptical arcs
    /// (`A`, drawn as cubic curves) and the closing (`Z`).
    ///
    /// The coordinates stay in the SVG's own space (its `viewBox`): scale the path when
    /// drawing it.
    ///
    /// - Parameter svgPathData: The path data, like `"M10,10 l20,0 v20 z"`.
    ///
    /// - Throws: An `SVGPathDataError` when the data can't be read.
    public init(svgPathData: String) throws {
        self.init()

        var scanner = SVGPathDataScanner(svgPathData)
        var current = CGPoint.zero
        var subpathStart = CGPoint.zero
        // The second control point of the previous curve, reflected by the smooth curves.
        var lastCubicControl: CGPoint?
        var lastQuadControl: CGPoint?
        var command: Character?

        while let next = try scanner.nextCommandOrNumber() {

            // A number after a command's last numbers repeats the command (a move repeats
            // as a line).
            switch next {
                case .command(let letter):
                    command = letter
                case .number:
                    guard let previous = command else { throw SVGPathDataError.missingCommand }
                    scanner.pushBack(next)
                    command = previous == "M" ? "L" : previous == "m" ? "l" : previous
            }
            guard let letter = command else { throw SVGPathDataError.missingCommand }

            let isRelative = letter.isLowercase
            let origin = isRelative ? current : .zero
            func point() throws -> CGPoint {
                let x = try scanner.number(for: letter)
                let y = try scanner.number(for: letter)
                return CGPoint(x: origin.x + x, y: origin.y + y)
            }

            var cubicControl: CGPoint?
            var quadControl: CGPoint?

            switch letter.uppercased() {

                case "M":
                    current = try point()
                    subpathStart = current
                    move(to: current)

                case "L":
                    current = try point()
                    addLine(to: current)

                case "H":
                    let x = try scanner.number(for: letter)
                    current = CGPoint(x: isRelative ? current.x + x : x, y: current.y)
                    addLine(to: current)

                case "V":
                    let y = try scanner.number(for: letter)
                    current = CGPoint(x: current.x, y: isRelative ? current.y + y : y)
                    addLine(to: current)

                case "C":
                    let control1 = try point()
                    let control2 = try point()
                    current = try point()
                    addCurve(to: current, control1: control1, control2: control2)
                    cubicControl = control2

                case "S":
                    let control1 = lastCubicControl.map { current.reflecting($0) } ?? current
                    let control2 = try point()
                    current = try point()
                    addCurve(to: current, control1: control1, control2: control2)
                    cubicControl = control2

                case "Q":
                    let control = try point()
                    current = try point()
                    addQuadCurve(to: current, control: control)
                    quadControl = control

                case "T":
                    let control = lastQuadControl.map { current.reflecting($0) } ?? current
                    current = try point()
                    addQuadCurve(to: current, control: control)
                    quadControl = control

                case "Z":
                    close()
                    current = subpathStart
                    // Nothing follows a close: a number after it is an error, not a repeat.
                    command = nil

                case "A":
                    let radii = CGSize(width: try scanner.number(for: letter), height: try scanner.number(for: letter))
                    let rotation = try scanner.number(for: letter)
                    let largeArc = try scanner.flag(for: letter)
                    let sweep = try scanner.flag(for: letter)
                    let end = try point()
                    for curve in Self.arcCurves(from: current, to: end, radii: radii, rotation: rotation, largeArc: largeArc, sweep: sweep) {
                        elements.append(curve)
                    }
                    current = end

                default:
                    throw SVGPathDataError.unsupportedCommand(letter)
            }

            lastCubicControl = cubicControl
            lastQuadControl = quadControl
        }
    }
}

extension PDFPath {

    /// An elliptical arc as cubic curves, at most a quarter turn each (the SVG
    /// specification's endpoint to center conversion).
    ///
    /// - Parameter start: The current point.
    /// - Parameter end: The arc's end.
    /// - Parameter radii: The ellipse's radii.
    /// - Parameter rotation: The ellipse's rotation, in degrees.
    /// - Parameter largeArc: Whether the arc is the larger of the two.
    /// - Parameter sweep: Whether the arc turns clockwise (y going down).
    ///
    /// - Returns: The curves, a line when a radius is zero, nothing when the ends meet.
    static func arcCurves(from start: CGPoint, to end: CGPoint, radii: CGSize, rotation: Double, largeArc: Bool, sweep: Bool) -> [Element] {
        guard start != end else { return [] }
        var rx = abs(Double(radii.width)), ry = abs(Double(radii.height))
        guard rx > 0, ry > 0 else { return [.line(to: end)] }

        let phi = rotation * .pi / 180
        let cosPhi = cos(phi), sinPhi = sin(phi)
        let (x0, y0, x1, y1) = (Double(start.x), Double(start.y), Double(end.x), Double(end.y))

        // The start in the ellipse's own axes, from the chord's middle.
        let dx = (x0 - x1) / 2, dy = (y0 - y1) / 2
        let xp = cosPhi * dx + sinPhi * dy
        let yp = -sinPhi * dx + cosPhi * dy

        // Radii too small to join the ends grow to the smallest that does.
        let lambda = (xp * xp) / (rx * rx) + (yp * yp) / (ry * ry)
        if lambda > 1 {
            rx *= lambda.squareRoot()
            ry *= lambda.squareRoot()
        }

        // The center.
        let numerator = rx * rx * ry * ry - rx * rx * yp * yp - ry * ry * xp * xp
        let denominator = rx * rx * yp * yp + ry * ry * xp * xp
        let coefficient = (largeArc == sweep ? -1.0 : 1.0) * max(0, numerator / denominator).squareRoot()
        let cxp = coefficient * rx * yp / ry
        let cyp = -coefficient * ry * xp / rx
        let cx = cosPhi * cxp - sinPhi * cyp + (x0 + x1) / 2
        let cy = sinPhi * cxp + cosPhi * cyp + (y0 + y1) / 2

        // The start angle and the angle swept.
        func angle(_ ux: Double, _ uy: Double, _ vx: Double, _ vy: Double) -> Double {
            atan2(ux * vy - uy * vx, ux * vx + uy * vy)
        }
        let startAngle = angle(1, 0, (xp - cxp) / rx, (yp - cyp) / ry)
        var sweptAngle = angle((xp - cxp) / rx, (yp - cyp) / ry, (-xp - cxp) / rx, (-yp - cyp) / ry)
        if !sweep, sweptAngle > 0 { sweptAngle -= 2 * .pi }
        if sweep, sweptAngle < 0 { sweptAngle += 2 * .pi }

        // A point of the unit circle, on the ellipse.
        func onEllipse(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: cx + rx * cosPhi * x - ry * sinPhi * y, y: cy + rx * sinPhi * x + ry * cosPhi * y)
        }

        let segments = max(1, Int((abs(sweptAngle) / (.pi / 2)).rounded(.up)))
        let delta = sweptAngle / Double(segments)
        let handle = 4.0 / 3.0 * tan(delta / 4)
        return (0..<segments).map { segment in
            let a1 = startAngle + Double(segment) * delta
            let a2 = a1 + delta
            let control1 = onEllipse(cos(a1) - handle * sin(a1), sin(a1) + handle * cos(a1))
            let control2 = onEllipse(cos(a2) + handle * sin(a2), sin(a2) - handle * cos(a2))
            // The last curve ends on the arc's end exactly.
            let to = segment == segments - 1 ? end : onEllipse(cos(a2), sin(a2))
            return .curve(to: to, control1: control1, control2: control2)
        }
    }
}

private extension CGPoint {

    /// The point mirrored through this one, as the smooth curves reflect a control point.
    func reflecting(_ point: CGPoint) -> CGPoint {
        CGPoint(x: 2 * x - point.x, y: 2 * y - point.y)
    }
}

/// Reads SVG path data, command letters and numbers.
///
/// Numbers can follow one another without a separator when the next one starts with a
/// sign or a second decimal point, as in `"-.2.1"` (-0.2 and 0.1) or `"1-2"`.
private struct SVGPathDataScanner {

    enum Token: Equatable {
        case command(Character)
        case number(Double)
    }

    private let characters: [Character]
    private var index = 0
    private var pushedBack: Token?

    init(_ string: String) {
        characters = Array(string)
    }

    mutating func pushBack(_ token: Token) {
        pushedBack = token
    }

    /// The next command or number, `nil` at the end.
    mutating func nextCommandOrNumber() throws -> Token? {
        if let token = pushedBack {
            pushedBack = nil
            return token
        }
        skipSeparators()
        guard index < characters.count else { return nil }

        let character = characters[index]
        if character.isLetter, character != "e", character != "E" {
            index += 1
            guard "MmLlHhVvCcSsQqTtAaZz".contains(character) else {
                throw PDFPath.SVGPathDataError.unsupportedCommand(character)
            }
            return .command(character)
        }
        return .number(try readNumber())
    }

    /// The next flag of an arc, `0` or `1`: it needs no separator before the next number.
    mutating func flag(for command: Character) throws -> Bool {
        skipSeparators()
        guard index < characters.count, characters[index] == "0" || characters[index] == "1" else {
            throw PDFPath.SVGPathDataError.missingNumbers(command: command)
        }
        defer { index += 1 }
        return characters[index] == "1"
    }

    /// The next number of a command.
    mutating func number(for command: Character) throws -> Double {
        if case .number(let value) = pushedBack {
            pushedBack = nil
            return value
        }
        skipSeparators()
        guard index < characters.count, !characters[index].isLetter else {
            throw PDFPath.SVGPathDataError.missingNumbers(command: command)
        }
        return try readNumber()
    }

    private mutating func skipSeparators() {
        while index < characters.count, characters[index].isWhitespace || characters[index] == "," {
            index += 1
        }
    }

    private mutating func readNumber() throws -> Double {
        let start = index
        var hasDot = false
        var hasExponent = false

        if index < characters.count, characters[index] == "-" || characters[index] == "+" {
            index += 1
        }
        while index < characters.count {
            let character = characters[index]
            if character.isNumber {
                index += 1
            } else if character == ".", !hasDot, !hasExponent {
                hasDot = true
                index += 1
            } else if character == "e" || character == "E", !hasExponent {
                hasExponent = true
                index += 1
                if index < characters.count, characters[index] == "-" || characters[index] == "+" {
                    index += 1
                }
            } else {
                break
            }
        }

        guard index > start, let value = Double(String(characters[start..<index])) else {
            throw PDFPath.SVGPathDataError.unexpectedCharacter(characters[min(start, characters.count - 1)])
        }
        return value
    }
}
