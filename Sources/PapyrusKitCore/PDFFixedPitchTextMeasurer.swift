import Foundation

/// A measurer giving every character the same width, for testing layouts anywhere.
///
/// Its metrics are predictable rather than true: each character is `advance × font size`
/// wide, each line `lineSpacing × font size` tall (or the text's line height). The lines
/// break at spaces and at line feeds. Use the platform's engine for real documents.
///
public struct PDFFixedPitchTextMeasurer: PDFTextMeasuring {

    /// A character's width, as a fraction of the font size.
    public var advance: CGFloat
    /// A line's height, as a multiple of the font size.
    public var lineSpacing: CGFloat

    /// Creates a measurer.
    ///
    /// - Parameter advance: A character's width, as a fraction of the font size.
    /// - Parameter lineSpacing: A line's height, as a multiple of the font size.
    public init(advance: CGFloat = 0.5, lineSpacing: CGFloat = 1.2) {
        self.advance = advance
        self.lineSpacing = lineSpacing
    }

    public func measure(_ text: PDFText, width: CGFloat?) -> PDFTextMetrics {

        // Every character with its width, the line feeds included.
        let characters = text.runs.flatMap { run in
            run.string.map { (character: $0, width: run.font.size * advance) }
        }
        guard !characters.isEmpty else {
            return .init(size: .zero, lastGlyphBottomRight: nil)
        }
        let largestFont = text.runs.filter { !$0.string.isEmpty }.map(\.font.size).max() ?? 0
        let lineHeight = text.lineHeight ?? largestFont * lineSpacing

        // Greedy word wrapping: a word moves to the next line when it overflows it.
        var lines: [CGFloat] = [0]
        var word: CGFloat = 0
        var spaceBeforeWord: CGFloat = 0
        func endWord() {
            let line = lines[lines.count - 1]
            if let width, line > 0, line + spaceBeforeWord + word > width {
                lines.append(word)
            } else {
                lines[lines.count - 1] = line + spaceBeforeWord + word
            }
            word = 0
            spaceBeforeWord = 0
        }
        for (character, characterWidth) in characters {
            if character == "\n" {
                endWord()
                lines.append(0)
            } else if character == " " {
                endWord()
                spaceBeforeWord += characterWidth
            } else {
                word += characterWidth
            }
        }
        endWord()

        let usedWidth = lines.max() ?? 0
        let lastLine = lines[lines.count - 1]
        let lastLineStart: CGFloat = switch text.alignment {
            case .left, .justified: 0
            case .center: ((width ?? usedWidth) - lastLine) / 2
            case .right: (width ?? usedWidth) - lastLine
        }
        let height = CGFloat(lines.count) * lineHeight
        return .init(
            size: CGSize(width: usedWidth, height: height),
            lastGlyphBottomRight: CGPoint(x: lastLineStart + lastLine, y: height)
        )
    }
}
