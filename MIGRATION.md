# Migrating from PapyrusKit 1.x to 2.0

2.0 splits PapyrusKit in two:

- **`PapyrusKitCore`**: the layout (pagination, columns, headers and footers, text boxes)
  and its value types. It needs Foundation only and builds on iOS, macOS, Linux and
  Android.
- **`PapyrusKit`**: the Core Graphics engine (`CoreGraphicsPDFEngine`), on iOS. It
  re-exports `PapyrusKitCore`.

The layout no longer draws. It produces pages of drawing commands
(`PDFLaidOutDocument`), which an engine plays. The engine also measures the texts, the
only thing the layout asks of the platform. Another platform reuses the whole layout by
writing its own engine (`PDFRenderingEngine`).

An iOS project keeps importing `PapyrusKit`. Update the dependency:

```swift
.package(url: "https://github.com/thomasalbert1993/PapyrusKit.git", from: "2.0.0")
```

Migrating from 0.4? Follow [MIGRATION-1.0.md](MIGRATION-1.0.md) first.

## Source-breaking changes

The layout's API no longer uses UIKit types. The iOS ones convert with an initializer:

| 1.x | 2.0 | From UIKit |
| --- | --- | --- |
| `UIColor` | `PDFColor` | `PDFColor(uiColor)` |
| `UIFont` (watermark) | `PDFFont` | `PDFFont(uiFont)` |
| `UIEdgeInsets` | `PDFEdgeInsets` | `PDFEdgeInsets(insets)` |
| `NSTextAlignment` | `PDFTextAlignment` | `PDFTextAlignment(alignment)` |
| `CGLineCap` | `PDFLineCap` | — |
| `AttributedString` in `PDFTextBox` | `PDFText` | `PDFText(attributedString)` |

Literals keep compiling: `.black`, `.white`, `.red`, `.gray`, `.clear`, `.zero`,
`.init(top:left:bottom:right:)`, `.left`, `.center`, `.right`, `.butt`.

### 1. Colors are `PDFColor`

`PDFDrawableElement.line(color:)`, `.rect(fillColor:borderColor:)`,
`.ellipse(fillColor:borderColor:)`, the colors of `PDFTextBox` and
`PDFRenderer.watermarkColor` take a `PDFColor`.

```swift
// Before
.rect(frame: frame, fillColor: UIColor(white: 0.96, alpha: 1))
renderer.watermarkColor = UIColor.red.withAlphaComponent(0.2)

// After
.rect(frame: frame, fillColor: PDFColor(white: 0.96))
renderer.watermarkColor = PDFColor.red.withAlpha(0.2)
// or, from a UIKit color
.rect(frame: frame, fillColor: PDFColor(brandColor))
```

`PDFColor(_:)` resolves dynamic colors in the light appearance.

### 2. Insets and alignments

`PDFLayout.margins` and `PDFBlock.margins` are `PDFEdgeInsets`. The `alignment:` of
`PDFTextBox` is a `PDFTextAlignment`, without `.natural`: it becomes `.left`.

```swift
// A UIEdgeInsets or NSTextAlignment kept in your own types
PDFBlock(elements: elements, margins: PDFEdgeInsets(cell.padding))
PDFTextBox(attributedString: string, alignment: PDFTextAlignment(cell.alignment))
```

### 3. Custom elements return drawing commands

A `PDFDrawableElement` no longer gets a `CGContext`. It returns
`PDFDrawingCommand`s, in its block's coordinates, like `relativeFrame`; the layout moves
them to where the block lands. There is no more `offset` to add.

| Core Graphics | Command |
| --- | --- |
| `saveGState` / `restoreGState` | `.saveState` / `.restoreState` |
| `translateBy`, `scaleBy`, `rotate(by:)` | `.translate(x:y:)`, `.scale(x:y:)`, `.rotate(radians:)` |
| a path filled | `.fill(path, color:)` |
| a path stroked | `.stroke(path, style: PDFStrokeStyle(color:width:lineCap:))` |
| `drawPath(using: .fillStroke)` | `.fillAndStroke(path, fill:stroke:)` |
| a text | `.text(PDFText, frame:)`, or a `PDFTextBox` |

Paths are `PDFPath`: moves, lines, curves, rectangles, rounded rectangles and ellipses.
A shape from a vector file comes from its SVG path data:
`PDFPath(svgPathData: "M20.4,0C9.1,0…Z")`. The arcs (`A`) aren't supported.

```swift
// Before
PDFDrawableElement(relativeFrame: frame) { context, offset in
    context.setFillColor(UIColor.black.cgColor)
    context.addPath(UIBezierPath(ovalIn: frame.offsetBy(vector: offset)).cgPath)
    context.fillPath()
}

// After
PDFDrawableElement(relativeFrame: frame, commands: [
    .fill(.ellipse(in: frame), color: .black),
])
```

An element whose drawing depends on its page gets the `DrawingInfo` alone:

```swift
// Before
PDFDrawableElement(relativeFrame: frame) { context, offset, info in … }

// After
PDFDrawableElement(relativeFrame: frame) { info in
    info.isLastBlockOnPage ? shortBarCommands : barCommands
}
```

The commands save and restore nothing but the transform: each one sets its own colors
and line width.

### 4. Drawing methods return commands

| 1.x | 2.0 |
| --- | --- |
| `PDFBlock.draw(at:in:info:)` | `PDFBlock.commands(at:info:)` |
| `PDFTextBox.draw(at:in:)` | `PDFTextBox.commands(at:)` |
| `PDFTextBox.attributedString` | `PDFTextBox.text`, a `PDFText` |

To draw commands in a `CGContext` yourself, use `CoreGraphicsPDFEngine.play(_:in:)`.

### 5. Text boxes measure with an engine

`PDFTextBox` measures its text with a `PDFTextMeasuring`. On iOS, the
`attributedString:` initializer still compiles: it measures with a Core Graphics engine
by default. Pass the renderer's engine to keep the measurement and the drawing together:

```swift
func renderBlocks(maxWidth: CGFloat, renderer: PDFRenderer) throws -> [PDFBlock] {
    let title = PDFTextBox(attributedString: string, maxWidth: maxWidth, measurer: renderer.engine)
    …
}
```

The portable initializer takes a `PDFText`:

```swift
let text = PDFText("Camera", font: .named("Satoshi-Bold", size: 8))
    + PDFText(" · 2 lenses", font: .named("Satoshi-Medium", size: 8), color: .gray)
let title = PDFTextBox(text: text, maxWidth: maxWidth, measurer: renderer.engine)
```

### 6. The renderer has an engine

On iOS, `PDFRenderer(layout:)` still renders with the Core Graphics engine. Elsewhere,
and to choose the engine, use `PDFRenderer(layout:engine:)`. `PDFRenderer` is no longer
open to `required init` overrides; it was already `final`.

`renderer.layOut()` returns the laid out document without drawing it: its pages and
their commands, to test a layout or to hand to another engine.

### 7. `CGVector` helpers stay on Apple platforms

`CGRect.offsetBy(vector:)` and `CGPoint.add(vector:)` / `adding(vector:)` come with
`PapyrusKit`, not `PapyrusKitCore`: Foundation has no `CGVector` on Linux.

## Behavior changes

These compile unchanged. Render your documents before and after, and compare them.

- **Text boxes keep fonts, colors, underlines and strikethroughs only.** Other attributes
  of an `AttributedString` (kerning, baseline offset, links, attachments, a paragraph
  style of its own) are dropped. The box's alignment and line height apply, as before.
- **Runs without a font are in the 12-point system font** rather than TextKit's default
  Helvetica.
- **Colors are resolved in the light appearance.** A dynamic color like `.label` draws
  as it does in light mode, whatever the appearance of the code rendering the PDF.
- **`PDFVectorImage` becomes an image command.** Only the Core Graphics engine draws it.
  Another platform's engine skips it.

The layout itself doesn't change: the same blocks land on the same pages, in the same
places, and the Core Graphics engine measures and draws the texts as before.

## Platforms

| Product | Platforms |
| --- | --- |
| `PapyrusKitCore` | iOS 17+, macOS 15+, Linux, Android: Foundation only |
| `PapyrusKit` | iOS and iPadOS 17+ |

The package now requires Swift 6.2 (it was 6.3).

## Testing a layout

`PDFFixedPitchTextMeasurer` gives every character the same width: layouts measured with
it are predictable anywhere, Linux included. With an engine that draws nothing, a test
checks the laid out document's commands:

```swift
struct TestEngine: PDFRenderingEngine {
    let measurer = PDFFixedPitchTextMeasurer()
    func measure(_ text: PDFText, width: CGFloat?) -> PDFTextMetrics { measurer.measure(text, width: width) }
    func render(_ document: PDFLaidOutDocument) throws -> Data { Data() }
}

let renderer = PDFRenderer(layout: .default, engine: TestEngine())
renderer.sections = [PDFSection(template: InvoiceTemplate(invoice: invoice))]
let document = try renderer.layOut()
#expect(document.pages.count == 2)
```

## Checklist

1. Point the package dependency at `from: "2.0.0"`.
2. Replace the `UIColor` values given to PapyrusKit with `PDFColor`, and the
   `UIEdgeInsets` and `NSTextAlignment` ones with `PDFEdgeInsets` and `PDFTextAlignment`.
3. Rewrite the custom elements' Core Graphics closures as drawing commands.
4. Replace `draw(at:in:)` calls with `commands(at:)`.
5. Optionally, pass `measurer: renderer.engine` to the text boxes.
6. Render your documents and compare them with the previous version, using the list of
   behavior changes above.

These searches find most of the places to update:

```sh
grep -rn "UIColor\|UIEdgeInsets\|NSTextAlignment" --include=*.swift .
grep -rn "PDFDrawableElement(relativeFrame" --include=*.swift .
grep -rn "\.draw(at:" --include=*.swift .
```
