#if canImport(UIKit)

import Foundation
import UIKit

extension PDFRenderer {

    /// A renderer drawing with the Core Graphics engine.
    ///
    /// - Parameter layout: The document layout.
    public convenience init(layout: PDFLayout) {
        self.init(layout: layout, engine: CoreGraphicsPDFEngine())
    }
}

extension PDFTextBox {

    /// A box for an attributed string, measured with the Core Graphics engine unless told
    /// otherwise.
    ///
    /// The fonts, colors, underlines and strikethroughs of the string are kept, see
    /// `PDFText.init(_:)`. Underline and strikethrough come with
    /// `AttributedString.init(string:font:color:underlined:strikethrough:)`.
    ///
    /// - Parameter attributedString: The attributed text.
    /// - Parameter lineHeight: The custom line height.
    /// - Parameter maxWidth: The box max width (including padding).
    /// - Parameter fixedWidth: The box fixed width (including padding).
    /// - Parameter fixedHeight: The box fixed height (including padding), the text being
    ///   vertically centered in it.
    /// - Parameter alignment: The text alignment.
    /// - Parameter backgroundColor: The background color.
    /// - Parameter borderColor: The border color.
    /// - Parameter borderThickness: The border thickness (`0` means no border).
    /// - Parameter cornerRadius: The corner radius.
    /// - Parameter padding: The inner padding.
    /// - Parameter measurer: Measures the text: the engine of the renderer drawing the box.
    public init(
        attributedString: AttributedString,
        lineHeight: CGFloat? = nil,
        maxWidth: CGFloat? = nil,
        fixedWidth: CGFloat? = nil,
        fixedHeight: CGFloat? = nil,
        alignment: PDFTextAlignment = .left,
        backgroundColor: PDFColor? = nil,
        borderColor: PDFColor = .black,
        borderThickness: CGFloat = 0,
        cornerRadius: CGFloat = 0,
        padding: CGSize = .zero,
        measurer: any PDFTextMeasuring = CoreGraphicsPDFEngine())
    {
        self.init(
            text: PDFText(attributedString),
            lineHeight: lineHeight,
            maxWidth: maxWidth,
            fixedWidth: fixedWidth,
            fixedHeight: fixedHeight,
            alignment: alignment,
            backgroundColor: backgroundColor,
            borderColor: borderColor,
            borderThickness: borderThickness,
            cornerRadius: cornerRadius,
            padding: padding,
            measurer: measurer
        )
    }
}

#endif
