import Foundation

/// A vector image read from an SVG document, drawn as paths: logos and icons, kept as
/// vectors on every platform.
///
/// ```swift
/// let logo = try PDFSVGDocument(svg: svgString)
/// let frame = CGRect(x: 0, y: 0, width: 60, height: 60 / logo.aspectRatio)
/// PDFDrawableElement(relativeFrame: frame, commands: logo.commands(in: frame))
/// ```
///
/// It reads the filled shapes of simple documents, like the ones design tools export:
/// - the `viewBox` (or the `width` and `height`);
/// - the `<path>`, `<rect>`, `<circle>`, `<ellipse>` and `<polygon>` elements, in groups
///   (`<g>`) or not;
/// - their fill: the `fill` attribute, the `style` attribute, or a class of a `<style>`
///   sheet (`.logo{fill:#1100f2}`); a color as `#rgb`, `#rrggbb`, `rgb(…)`, `black`,
///   `white` or `none`, with `fill-opacity`;
/// - their `transform`: `translate`, `scale` and `rotate`.
///
/// The strokes, gradients, clipping paths, masks, texts and images aren't drawn, nor what
/// a `<defs>` holds besides its style sheet. The shapes are filled with the nonzero rule.
///
/// It needs no XML parser: it reads anywhere Swift does.
///
public struct PDFSVGDocument: Equatable, Sendable {

    /// A filled shape.
    public struct Shape: Equatable, Sendable {

        /// The shape, in the document's coordinates (before its transforms).
        public var path: PDFPath
        /// The fill color.
        public var color: PDFColor
        /// The transforms applied to the shape, outermost first: `.translate`, `.scale`
        /// and `.rotate` commands.
        public var transforms: [PDFDrawingCommand]

        /// Creates a shape.
        ///
        /// - Parameter path: The shape.
        /// - Parameter color: The fill color.
        /// - Parameter transforms: The transforms applied to the shape, outermost first.
        public init(path: PDFPath, color: PDFColor, transforms: [PDFDrawingCommand] = []) {
            self.path = path
            self.color = color
            self.transforms = transforms
        }
    }

    /// Why a document can't be read.
    public enum ReadingError: Error, Equatable {
        /// The document gives neither a `viewBox` nor a size.
        case missingViewBox
        /// A path's data can't be read.
        case pathData(PDFPath.SVGPathDataError)
        /// A transform other than `translate`, `scale` and `rotate`.
        case unsupportedTransform(String)
        /// A color that isn't `#rgb`, `#rrggbb`, `rgb(…)`, `black`, `white` or `none`.
        case unsupportedColor(String)
        /// A shape's attribute that isn't a number.
        case invalidNumber(String)
    }

    /// The document's coordinates: what the image shows.
    public var viewBox: CGRect
    /// The filled shapes, in drawing order.
    public var shapes: [Shape]

    /// Creates a document from its shapes.
    ///
    /// - Parameter viewBox: The document's coordinates.
    /// - Parameter shapes: The filled shapes, in drawing order.
    public init(viewBox: CGRect, shapes: [Shape]) {
        self.viewBox = viewBox
        self.shapes = shapes
    }

    /// The image's width over its height.
    public var aspectRatio: CGFloat {
        viewBox.height > 0 ? viewBox.width / viewBox.height : 1
    }

    /// The commands drawing the image in a frame, scaled to fit it and centered.
    ///
    /// - Parameter frame: The frame.
    ///
    /// - Returns: The drawing commands.
    public func commands(in frame: CGRect) -> [PDFDrawingCommand] {
        guard viewBox.width > 0, viewBox.height > 0 else { return [] }

        let scale = min(frame.width / viewBox.width, frame.height / viewBox.height)
        let origin = CGPoint(
            x: frame.minX + (frame.width - viewBox.width * scale) / 2,
            y: frame.minY + (frame.height - viewBox.height * scale) / 2
        )

        var commands: [PDFDrawingCommand] = [
            .saveState,
            .translate(x: origin.x, y: origin.y),
            .scale(x: scale, y: scale),
            .translate(x: -viewBox.minX, y: -viewBox.minY),
        ]
        for shape in shapes {
            if shape.transforms.isEmpty {
                commands.append(.fill(shape.path, color: shape.color))
            } else {
                commands += [.saveState] + shape.transforms + [.fill(shape.path, color: shape.color), .restoreState]
            }
        }
        commands.append(.restoreState)
        return commands
    }


    //-----------------
    // MARK: Reading
    //-----------------

    /// Reads an SVG document.
    ///
    /// - Parameter svg: The document's text.
    ///
    /// - Throws: A `ReadingError` when the document can't be read.
    public init(svg: String) throws {
        let tags = SVGTagScanner(svg).tags()
        let classes = try Self.classRules(in: tags)

        var viewBox: CGRect?
        var shapes = [Shape]()
        // What the groups give their content, the innermost last.
        var contexts = [Style()]
        var defsDepth = 0

        for tag in tags {
            switch tag {

                case .open(let name, let attributes, let selfClosing):
                    if name == "defs" {
                        if !selfClosing { defsDepth += 1 }
                        continue
                    }
                    guard defsDepth == 0 else { continue }

                    if name == "svg", viewBox == nil {
                        viewBox = try Self.viewBox(of: attributes)
                    }

                    let style = try contexts[contexts.count - 1].inherited(by: attributes, classes: classes)

                    if name == "g" || name == "svg" {
                        if !selfClosing { contexts.append(style) }
                        continue
                    }
                    guard let path = try Self.path(of: name, attributes: attributes),
                          case .color(let color) = style.fill
                    else { continue }
                    shapes.append(Shape(path: path, color: color.withAlpha(color.alpha * style.fillOpacity), transforms: style.transforms))

                case .close(let name):
                    if name == "defs" {
                        defsDepth = max(0, defsDepth - 1)
                    } else if defsDepth == 0, name == "g" || name == "svg", contexts.count > 1 {
                        contexts.removeLast()
                    }

                case .text:
                    break
            }
        }

        guard let viewBox else { throw ReadingError.missingViewBox }
        self.init(viewBox: viewBox, shapes: shapes)
    }
}


//---------------------
// MARK: Reading Parts
//---------------------

private extension PDFSVGDocument {

    /// A fill.
    enum Paint: Equatable {
        case color(PDFColor)
        case none
    }

    /// What an element gets from its groups and gives its content.
    struct Style {
        var fill = Paint.color(.black)
        var fillOpacity = 1.0
        var transforms = [PDFDrawingCommand]()

        /// The style of an element: its group's, overridden by its attributes, then its
        /// classes' rules, then its `style` attribute (the CSS precedence).
        func inherited(by attributes: [String: String], classes: [String: [String: String]]) throws -> Style {
            var style = self
            var properties = [String: String]()
            if let fill = attributes["fill"] { properties["fill"] = fill }
            if let opacity = attributes["fill-opacity"] { properties["fill-opacity"] = opacity }
            for name in (attributes["class"] ?? "").split(whereSeparator: \.isWhitespace) {
                properties.merge(classes[String(name)] ?? [:]) { $1 }
            }
            properties.merge(PDFSVGDocument.declarations(attributes["style"] ?? "")) { $1 }

            if let fill = properties["fill"] {
                style.fill = try PDFSVGDocument.paint(fill)
            }
            if let opacity = properties["fill-opacity"].flatMap(Double.init) {
                style.fillOpacity = opacity
            }
            if let transform = attributes["transform"] {
                style.transforms += try PDFSVGDocument.transforms(transform)
            }
            return style
        }
    }

    /// The rules of the class selectors of the style sheets: their declarations by class name.
    static func classRules(in tags: [SVGTagScanner.Tag]) throws -> [String: [String: String]] {
        var rules = [String: [String: String]]()
        var inStyle = false
        for tag in tags {
            switch tag {
                case .open("style", _, let selfClosing):
                    inStyle = !selfClosing
                case .close("style"):
                    inStyle = false
                case .text(let text) where inStyle:
                    let css = text.replacingOccurrences(of: "<![CDATA[", with: "").replacingOccurrences(of: "]]>", with: "")
                    for rule in css.split(separator: "}") {
                        let parts = rule.split(separator: "{", maxSplits: 1)
                        guard parts.count == 2 else { continue }
                        let block = declarations(String(parts[1]))
                        for selector in parts[0].split(separator: ",") {
                            let selector = selector.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard selector.hasPrefix("."), !selector.contains(" ") else { continue }
                            rules[String(selector.dropFirst()), default: [:]].merge(block) { $1 }
                        }
                    }
                default:
                    break
            }
        }
        return rules
    }

    /// The declarations of a CSS block or `style` attribute, like `fill:#000;opacity:1`.
    static func declarations(_ text: String) -> [String: String] {
        var declarations = [String: String]()
        for declaration in text.split(separator: ";") {
            let parts = declaration.split(separator: ":", maxSplits: 1)
            guard parts.count == 2 else { continue }
            declarations[parts[0].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()] = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return declarations
    }

    /// A fill's value.
    static func paint(_ value: String) throws -> Paint {
        let value = value.trimmingCharacters(in: .whitespaces).lowercased()
        switch value {
            case "none", "transparent": return .none
            case "black", "currentcolor": return .color(.black)
            case "white": return .color(.white)
            default: break
        }
        if value.hasPrefix("#") {
            var hex = String(value.dropFirst())
            if hex.count == 3 {
                hex = hex.map { "\($0)\($0)" }.joined()
            }
            if hex.count == 6, let rgb = UInt32(hex, radix: 16) {
                return .color(PDFColor(hex: rgb))
            }
        }
        if value.hasPrefix("rgb("), value.hasSuffix(")") {
            let components = value.dropFirst(4).dropLast().split { $0 == "," || $0 == " " }.compactMap { Double($0) }
            if components.count == 3 {
                return .color(PDFColor(red: components[0] / 255, green: components[1] / 255, blue: components[2] / 255))
            }
        }
        throw ReadingError.unsupportedColor(value)
    }

    /// The transforms of a `transform` attribute, outermost first.
    static func transforms(_ value: String) throws -> [PDFDrawingCommand] {
        var commands = [PDFDrawingCommand]()
        for function in value.split(separator: ")") {
            let parts = function.split(separator: "(", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let name = parts[0].trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ",")))
            let arguments = numbers(String(parts[1]))
            switch (name, arguments.count) {
                case ("translate", 1):
                    commands.append(.translate(x: arguments[0], y: 0))
                case ("translate", 2):
                    commands.append(.translate(x: arguments[0], y: arguments[1]))
                case ("scale", 1):
                    commands.append(.scale(x: arguments[0], y: arguments[0]))
                case ("scale", 2):
                    commands.append(.scale(x: arguments[0], y: arguments[1]))
                case ("rotate", 1):
                    commands.append(.rotate(radians: arguments[0] * .pi / 180))
                case ("rotate", 3):
                    commands += [
                        .translate(x: arguments[1], y: arguments[2]),
                        .rotate(radians: arguments[0] * .pi / 180),
                        .translate(x: -arguments[1], y: -arguments[2]),
                    ]
                default:
                    throw ReadingError.unsupportedTransform(String(function) + ")")
            }
        }
        return commands
    }

    /// The `viewBox` of the root element, or its size.
    static func viewBox(of attributes: [String: String]) throws -> CGRect {
        if let viewBox = attributes["viewBox"] {
            let values = numbers(viewBox)
            if values.count == 4 {
                return CGRect(x: values[0], y: values[1], width: values[2], height: values[3])
            }
        }
        if let width = attributes["width"].flatMap(leadingNumber), let height = attributes["height"].flatMap(leadingNumber) {
            return CGRect(x: 0, y: 0, width: width, height: height)
        }
        throw ReadingError.missingViewBox
    }

    /// The path of a shape element, `nil` for another element.
    static func path(of name: String, attributes: [String: String]) throws -> PDFPath? {
        func number(_ key: String, default value: CGFloat? = nil) throws -> CGFloat {
            guard let text = attributes[key] else {
                if let value { return value }
                throw ReadingError.invalidNumber(key)
            }
            guard let number = leadingNumber(text) else { throw ReadingError.invalidNumber(key) }
            return number
        }

        switch name {
            case "path":
                do {
                    return try PDFPath(svgPathData: attributes["d"] ?? "")
                } catch let error as PDFPath.SVGPathDataError {
                    throw ReadingError.pathData(error)
                }

            case "rect":
                let rect = CGRect(x: try number("x", default: 0), y: try number("y", default: 0), width: try number("width"), height: try number("height"))
                let radius = try number("rx", default: attributes["ry"].flatMap(leadingNumber) ?? 0)
                return .roundedRect(rect, cornerRadius: min(radius, rect.width / 2, rect.height / 2))

            case "circle":
                let radius = try number("r")
                let center = CGPoint(x: try number("cx", default: 0), y: try number("cy", default: 0))
                return .ellipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))

            case "ellipse":
                let radii = CGSize(width: try number("rx"), height: try number("ry"))
                let center = CGPoint(x: try number("cx", default: 0), y: try number("cy", default: 0))
                return .ellipse(in: CGRect(x: center.x - radii.width, y: center.y - radii.height, width: 2 * radii.width, height: 2 * radii.height))

            case "polygon":
                let values = numbers(attributes["points"] ?? "")
                guard values.count >= 4 else { return nil }
                var path = PDFPath()
                for index in stride(from: 0, to: values.count - 1, by: 2) {
                    let point = CGPoint(x: values[index], y: values[index + 1])
                    index == 0 ? path.move(to: point) : path.addLine(to: point)
                }
                path.close()
                return path

            default:
                return nil
        }
    }

    /// The numbers of a list separated by spaces or commas.
    static func numbers(_ text: String) -> [CGFloat] {
        text.split { $0 == "," || $0.isWhitespace }.compactMap { Double($0).map { CGFloat($0) } }
    }

    /// The number a length starts with, its unit (`px`) dropped.
    static func leadingNumber(_ text: String) -> CGFloat? {
        let number = text.trimmingCharacters(in: .whitespaces).prefix { $0.isNumber || $0 == "." || $0 == "-" || $0 == "+" || $0 == "e" || $0 == "E" }
        return Double(number).map { CGFloat($0) }
    }
}


//-----------------
// MARK: Scanning
//-----------------

/// Splits an SVG document into its tags and the text between them.
///
/// The comments, the processing instructions and the declarations (`<?xml…?>`,
/// `<!DOCTYPE…>`) are skipped.
struct SVGTagScanner {

    enum Tag: Equatable {
        /// An opening tag, with its attributes; a self-closing one (`<path/>`) has no closing tag.
        case open(name: String, attributes: [String: String], selfClosing: Bool)
        /// A closing tag.
        case close(name: String)
        /// The text between two tags.
        case text(String)
    }

    private let text: String

    init(_ text: String) {
        self.text = text
    }

    func tags() -> [Tag] {
        var tags = [Tag]()
        var index = text.startIndex

        while index < text.endIndex {
            guard let open = text[index...].firstIndex(of: "<") else {
                tags.append(.text(String(text[index...])))
                break
            }
            if open > index {
                tags.append(.text(String(text[index..<open])))
            }
            let rest = text[open...]

            if rest.hasPrefix("<!--") {
                index = rest.range(of: "-->")?.upperBound ?? text.endIndex
            } else if rest.hasPrefix("<![CDATA[") {
                let end = rest.range(of: "]]>")
                tags.append(.text(String(text[rest.index(open, offsetBy: 9)..<(end?.lowerBound ?? text.endIndex)])))
                index = end?.upperBound ?? text.endIndex
            } else if rest.hasPrefix("<?") || rest.hasPrefix("<!") {
                index = rest.firstIndex(of: ">").map { text.index(after: $0) } ?? text.endIndex
            } else {
                let end = tagEnd(from: open)
                tags.append(tag(String(text[text.index(after: open)..<end])))
                index = end < text.endIndex ? text.index(after: end) : end
            }
        }
        return tags
    }

    /// The `>` closing a tag, the quoted values skipped.
    private func tagEnd(from start: String.Index) -> String.Index {
        var quote: Character?
        var index = start
        while index < text.endIndex {
            let character = text[index]
            if let open = quote {
                if character == open { quote = nil }
            } else if character == "\"" || character == "'" {
                quote = character
            } else if character == ">" {
                return index
            }
            index = text.index(after: index)
        }
        return text.endIndex
    }

    /// A tag from what is between its brackets.
    private func tag(_ content: String) -> Tag {
        var content = Substring(content).trimmingCharacters(in: .whitespacesAndNewlines)[...]
        if content.hasPrefix("/") {
            return .close(name: content.dropFirst().trimmingCharacters(in: .whitespacesAndNewlines))
        }
        let selfClosing = content.hasSuffix("/")
        if selfClosing { content = content.dropLast() }

        let name = String(content.prefix { !$0.isWhitespace })
        var attributes = [String: String]()
        var rest = content.dropFirst(name.count)
        while let equal = rest.firstIndex(of: "=") {
            let key = rest[..<equal].trimmingCharacters(in: .whitespacesAndNewlines)
            var valueStart = rest.index(after: equal)
            while valueStart < rest.endIndex, rest[valueStart].isWhitespace { valueStart = rest.index(after: valueStart) }
            guard valueStart < rest.endIndex else { break }
            let quote = rest[valueStart]
            if quote == "\"" || quote == "'" {
                let start = rest.index(after: valueStart)
                let end = rest[start...].firstIndex(of: quote) ?? rest.endIndex
                attributes[key] = String(rest[start..<end])
                rest = end < rest.endIndex ? rest[rest.index(after: end)...] : rest[end...]
            } else {
                let end = rest[valueStart...].firstIndex(where: \.isWhitespace) ?? rest.endIndex
                attributes[key] = String(rest[valueStart..<end])
                rest = rest[end...]
            }
        }
        return .open(name: name, attributes: attributes, selfClosing: selfClosing)
    }
}
