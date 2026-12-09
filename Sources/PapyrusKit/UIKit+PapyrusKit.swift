#if canImport(UIKit)

import Foundation
import UIKit

//---------------
// MARK: Colors
//---------------

extension PDFColor {

    /// Creates a color from a UIKit one, resolved in the light appearance.
    ///
    /// - Parameter color: The color.
    public init(_ color: UIColor) {
        let resolved = color.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        if resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha) {
            self.init(red: red, green: green, blue: blue, alpha: alpha)
        }
        else if let sRGB = CGColorSpace(name: CGColorSpace.sRGB),
                let components = resolved.cgColor.converted(to: sRGB, intent: .defaultIntent, options: nil)?.components,
                components.count >= 4 {
            self.init(red: components[0], green: components[1], blue: components[2], alpha: components[3])
        }
        else {
            self = .black
        }
    }

    /// The UIKit color.
    public var uiColor: UIColor {
        UIColor(red: red, green: green, blue: blue, alpha: alpha)
    }
}


//--------------
// MARK: Fonts
//--------------

extension PDFFont {

    /// Creates a font from a UIKit one: the system font at its weight, any other by its
    /// PostScript name, italic when its traits are.
    ///
    /// - Parameter font: The font.
    public init(_ font: UIFont) {
        let isItalic = font.fontDescriptor.symbolicTraits.contains(.traitItalic)
        // The system fonts' names start with a dot and can't be looked up by name.
        if font.fontName.hasPrefix(".") {
            let traits = font.fontDescriptor.object(forKey: .traits) as? [UIFontDescriptor.TraitKey: Any]
            let weight = (traits?[.weight] as? CGFloat).map { Weight(UIFont.Weight($0)) } ?? .regular
            self = .system(size: font.pointSize, weight: weight, italic: isItalic)
        }
        else {
            self = .init(name: .postScript(font.fontName), size: font.pointSize, isItalic: isItalic)
        }
    }

    /// The UIKit font, the system font when the platform doesn't have a named one; italic
    /// when the font is and its family has an italic.
    public var uiFont: UIFont {
        let font = switch name {
            case .system(let weight):
                UIFont.systemFont(ofSize: size, weight: weight.uiFontWeight)
            case .postScript(let postScriptName):
                UIFont(name: postScriptName, size: size) ?? UIFont.systemFont(ofSize: size)
        }
        var traits = font.fontDescriptor.symbolicTraits
        guard isItalic, !traits.contains(.traitItalic) else { return font }
        traits.insert(.traitItalic)
        guard let descriptor = font.fontDescriptor.withSymbolicTraits(traits) else { return font }
        return UIFont(descriptor: descriptor, size: size)
    }
}

extension PDFFont.Weight {

    /// The closest weight to a UIKit one.
    ///
    /// - Parameter weight: The UIKit weight.
    public init(_ weight: UIFont.Weight) {
        self = Self.allCases.min { abs($0.uiFontWeight.rawValue - weight.rawValue) < abs($1.uiFontWeight.rawValue - weight.rawValue) } ?? .regular
    }

    /// The UIKit weight.
    public var uiFontWeight: UIFont.Weight {
        switch self {
            case .ultraLight: .ultraLight
            case .thin:       .thin
            case .light:      .light
            case .regular:    .regular
            case .medium:     .medium
            case .semibold:   .semibold
            case .bold:       .bold
            case .heavy:      .heavy
            case .black:      .black
        }
    }
}


//---------------------------
// MARK: Alignment & Insets
//---------------------------

extension PDFTextAlignment {

    /// Creates an alignment from a UIKit one, the natural one being the left one.
    ///
    /// - Parameter alignment: The alignment.
    public init(_ alignment: NSTextAlignment) {
        switch alignment {
            case .center:    self = .center
            case .right:     self = .right
            case .justified: self = .justified
            default:         self = .left
        }
    }

    /// The UIKit alignment.
    public var nsTextAlignment: NSTextAlignment {
        switch self {
            case .left:      .left
            case .center:    .center
            case .right:     .right
            case .justified: .justified
        }
    }
}

extension PDFEdgeInsets {

    /// Creates insets from UIKit ones.
    ///
    /// - Parameter insets: The insets.
    public init(_ insets: UIEdgeInsets) {
        self.init(top: insets.top, left: insets.left, bottom: insets.bottom, right: insets.right)
    }

    /// The UIKit insets.
    public var uiEdgeInsets: UIEdgeInsets {
        UIEdgeInsets(top: top, left: left, bottom: bottom, right: right)
    }
}


//-------------
// MARK: Texts
//-------------

extension PDFText {

    /// Creates a text from an attributed string, keeping its fonts, colors, underlines and
    /// strikethroughs (the other attributes are dropped).
    ///
    /// Without a font, a run is in the 12-point system font; without a color, in black.
    ///
    /// - Parameter attributedString: The attributed string.
    public init(_ attributedString: AttributedString) {
        self.init(NSAttributedString(attributedString))
    }

    /// Creates a text from an attributed string, keeping its fonts, colors, underlines and
    /// strikethroughs (the other attributes are dropped).
    ///
    /// Without a font, a run is in the 12-point system font; without a color, in black.
    ///
    /// - Parameter attributedString: The attributed string.
    public init(_ attributedString: NSAttributedString) {
        var runs = [PDFTextRun]()
        attributedString.enumerateAttributes(in: NSRange(location: 0, length: attributedString.length)) { attributes, range, _ in
            let font = (attributes[.font] as? UIFont).map(PDFFont.init) ?? .system(size: 12)
            let color = (attributes[.foregroundColor] as? UIColor).map(PDFColor.init) ?? .black
            runs.append(PDFTextRun(
                attributedString.attributedSubstring(from: range).string,
                font: font,
                color: color,
                underlined: (attributes[.underlineStyle] as? Int ?? 0) != 0,
                strikethrough: (attributes[.strikethroughStyle] as? Int ?? 0) != 0
            ))
        }
        self.init(runs: runs)
    }
}

extension NSAttributedString {

    /// Creates an attributed string from a text, its alignment and line height in its
    /// paragraph style, its lines breaking at word boundaries.
    ///
    /// - Parameter text: The text.
    public convenience init(_ text: PDFText) {
        let paragraphStyle = NSMutableParagraphStyle()
        if let lineHeight = text.lineHeight {
            paragraphStyle.minimumLineHeight = lineHeight
            paragraphStyle.maximumLineHeight = lineHeight
        }
        paragraphStyle.alignment = text.alignment.nsTextAlignment
        paragraphStyle.lineBreakMode = .byWordWrapping

        let string = NSMutableAttributedString()
        for run in text.runs {
            var attributes: [NSAttributedString.Key: Any] = [
                .font: run.font.uiFont,
                .foregroundColor: run.color.uiColor,
                .paragraphStyle: paragraphStyle,
            ]
            if run.isUnderlined {
                attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
            }
            if run.isStruckThrough {
                attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            }
            string.append(NSAttributedString(string: run.string, attributes: attributes))
        }
        self.init(attributedString: string)
    }
}

#endif
