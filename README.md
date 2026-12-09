# PapyrusKit

A lightweight Swift package for building rich, multi-page PDF documents.

PapyrusKit gives you a small, composable layout system. You describe your document as a stack of reusable **templates**, and the renderer takes care of the tedious parts: pagination, multi-column flow, headers, footers, watermarks, and text measurement.

The layout is portable: it needs Foundation only, and produces pages of drawing commands that a platform **engine** draws. PapyrusKit ships the Core Graphics engine for iOS; another platform, like Android, plugs in its own and reuses the whole layout.

## Features

- **Automatic pagination** — content flows across as many pages as needed.
- **Composable layout hierarchy** — `PDFSection` › `PDFBlock` › `PDFDrawableElement`.
- **Reusable templates** — encapsulate document fragments behind the `PDFTemplate` protocol.
- **Multi-column sections** — split a section into any number of columns with configurable spacing.
- **Rich text rendering** — `PDFTextBox` handles styled texts, wrapping, alignment, padding, borders, and backgrounds.
- **Headers & footers** — first-page, last-page, or every-page variants with page numbering and running headers.
- **Watermarks** — diagonal, styleable watermark stamped on every page.
- **Convenient units** — build layouts in inches or centimeters, with A4 and US Letter formats out of the box.
- **Vector drawing** — paths, lines, rects, and ellipses, clipping; SVG documents on every platform; SF Symbols and SVG assets on iOS, never as bitmaps.
- **Bitmaps** — photos and pictures rendered beforehand, on iOS.
- **Portable layout** — `PapyrusKitCore` runs on iOS, macOS, Linux, and Android; plug in your own rendering engine.

## Requirements

- Swift 6.2+
- `PapyrusKitCore`: iOS 17+, macOS 15+, Linux, Android — Foundation only.
- `PapyrusKit` (the Core Graphics engine): iOS 17+ or iPadOS 17+.

## Installation

Add PapyrusKit to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/thomasalbert1993/PapyrusKit.git", from: "2.2.0")
]
```

Then add one of its products to your target's dependencies:

```swift
.target(
    name: "YourTarget",
    dependencies: [
        // On iOS: the layout and the Core Graphics engine.
        .product(name: "PapyrusKit", package: "PapyrusKit"),
        // Elsewhere, or in a platform-agnostic module: the layout only.
        // .product(name: "PapyrusKitCore", package: "PapyrusKit"),
    ]
)
```

Or, in Xcode, use **File › Add Package Dependencies…** and paste the repository URL.

## Concepts

PapyrusKit organizes a document into three nested layers:

| Layer | Type | Role |
| --- | --- | --- |
| Section | `PDFSection` | Top-level unit. Stacks vertically, spans the full content width, and can be split into columns. |
| Block | `PDFBlock` | A group of elements that is kept together and flowed across pages/columns as a unit. |
| Element | `PDFDrawableElement` | The lowest level — the actual drawing (text, line, rect, ellipse, or custom drawing commands). |

Sections are produced by **templates** (`PDFTemplate`), which generate their blocks for a given column width. The `PDFRenderer` walks your sections, asks each template for its blocks, and lays them out across pages and columns.

The layout and the drawing are separate:

| Step | Who | Output |
| --- | --- | --- |
| Layout | `PDFRenderer.layOut()`, in `PapyrusKitCore` | A `PDFLaidOutDocument`: pages of `PDFDrawingCommand`s |
| Drawing | A `PDFRenderingEngine` | The PDF data |

The engine also measures the texts (`PDFTextMeasuring`), the only thing the layout asks of the platform.

## Usage

### 1. Define a template

A template conforms to `PDFTemplate` and returns the blocks that make up a fragment of your document. It measures its texts with the renderer's engine:

```swift
import PapyrusKit

struct TitleTemplate: PDFTemplate {

    let title: String

    func renderBlocks(maxWidth: CGFloat, renderer: PDFRenderer) throws -> [PDFBlock] {

        let textBox = PDFTextBox(
            text: PDFText(title, font: .system(size: 24, weight: .bold)),
            maxWidth: maxWidth,
            alignment: .center,
            measurer: renderer.engine
        )

        let block = PDFBlock(
            elements: [textBox.makeDrawableElement(at: .zero)],
            margins: .init(top: 0, left: 0, bottom: 20, right: 0)
        )

        return [block]
    }
}
```

### 2. Configure the renderer and render

```swift
let layout = PDFLayout(
    format: .a4,
    orientation: .portrait,
    margins: .init(
        top: .inches(0.5),
        left: .inches(0.5),
        bottom: .inches(0.5),
        right: .inches(0.5)
    )
)

let renderer = PDFRenderer(layout: layout) // on iOS: the Core Graphics engine
renderer.authorName = "Jane Doe"
renderer.website = "https://example.com"

renderer.sections = [
    PDFSection(template: TitleTemplate(title: "Invoice #1234")),
    PDFSection(template: BodyTemplate(), columns: 2, columnsSpacing: .centimeters(1)),
]

let data = try renderer.render()
try data.write(to: outputURL)
```

`PDFLayout.default` is also available as a ready-made A4, portrait, half-inch-margin layout. `PDFRenderer(layout:engine:)` picks the engine; `renderer.layOut()` returns the laid out pages without drawing them.

Rendering runs synchronously on the calling thread. Templates and closures can hold anything, model objects included, so a renderer isn't `Sendable`. To keep a large document off the main thread, build the renderer in the task that renders it, from `Sendable` data:

```swift
let data = try await Task.detached {
    let renderer = PDFRenderer(layout: .default)
    renderer.sections = [PDFSection(template: InvoiceTemplate(invoice: invoiceData))]
    return try renderer.render()
}.value
```

### 3. Add headers and footers

Headers and footers are driven by closures that return a `PDFBlock` for a given page and frame. Choose where they appear:

```swift
renderer.headerStyle = .firstPage(height: 60) { _, frame in
    // Build a header block sized to `frame`.
    HeaderTemplate().makeBlock(in: frame, measurer: renderer.engine)
}

renderer.footerStyle = .allPages(height: 30) { page, frame in
    let text = PDFTextBox(
        text: PDFText("Page \(page.page + 1) / \(page.pageCount)", font: .system(size: 10)),
        fixedWidth: frame.width,
        alignment: .right,
        measurer: renderer.engine
    )
    return PDFBlock(elements: [text.makeDrawableElement(at: .zero)])
}
```

`HeaderStyle` and `FooterStyle` each offer `.none`, a single-page variant (`.firstPage` / `.lastPage`), and an `.allPages` variant. Every variant receives a `PDFRenderer.PageInfo` with the page index, the page count, and the running header. A `.lastPage` footer only takes room on the last page: the content it would cover moves to a new page.

#### Running headers

Like a book showing its chapter title at the top of each page, a section can set a running header that the page headers show:

```swift
renderer.sections = [
    PDFSection(template: ChapterTemplate(title: "Act I"), position: .newPage, runningHeader: "Act I"),
    PDFSection(template: ScenesTemplate()), // no running header of its own: "Act I" stays in effect
    PDFSection(template: ChapterTemplate(title: "Act II"), position: .newPage, runningHeader: "Act II"),
]

renderer.headerStyle = .allPages(height: 30) { page, frame in
    let title = page.runningHeader ?? "My document"
    // Build the header block with `title`.
}
```

A page shows the running header in effect at its top: the latest one set up to the section of its first block. A section starting further down a page shows from the next one.

### 4. Add a watermark

```swift
renderer.watermark = "CONFIDENTIAL"
renderer.watermarkColor = PDFColor.red.withAlpha(0.2)
renderer.watermarkFont = .system(size: 52, weight: .bold)
```

The watermark is drawn diagonally, centered on every page.

## Text rendering

A `PDFText` is a styled text: runs, each with a font, a color, and optional underline and strikethrough. Runs join with `+`:

```swift
let title = PDFText("Camera", font: .named("Satoshi-Bold", size: 8))
    + PDFText(" · 2 lenses", font: .named("Satoshi-Medium", size: 8), color: .gray, strikethrough: true)
```

`PDFFont` is the system font at a weight (`.system(size:weight:italic:)`) or a font by its PostScript name (`.named(_:size:)`), upright or italic (`.italic()`); the engine falls back to the system font when the platform lacks a named one, and to upright when it has no italic for it. `PDFColor` holds sRGB components (`PDFColor(red:green:blue:alpha:)`, `PDFColor(white:)`, `PDFColor(hex:)`).

`PDFTextBox` is the workhorse for text. It measures and lays out a `PDFText`, and exposes styling for the surrounding box:

```swift
let box = PDFTextBox(
    text: PDFText("Hello, world", font: .system(size: 14)),
    maxWidth: 300,
    alignment: .left,
    backgroundColor: PDFColor(white: 0.95),
    borderColor: .gray,
    borderThickness: 1,
    cornerRadius: 8,
    padding: .init(width: 12, height: 8),
    measurer: renderer.engine
)
```

`box.outputSize` is the box's size, to lay out what follows; `box.lastGlyphBottomRightPosition(whenDrawingAt:)` gives where its text ends.

On iOS, a box also takes an `AttributedString`, its UIKit fonts and colors converted. A convenience initializer makes styling quick, underline and strikethrough included:

```swift
let string = AttributedString(
    string: "Underlined title",
    font: .boldSystemFont(ofSize: 18),
    color: .label,
    underlined: true,
    strikethrough: false
)
let box = PDFTextBox(attributedString: string, maxWidth: 300, measurer: renderer.engine)
```

`PDFColor(_:)`, `PDFFont(_:)`, `PDFEdgeInsets(_:)`, `PDFTextAlignment(_:)` and `PDFText(_:)` convert the UIKit types; `uiColor`, `uiFont`, `uiEdgeInsets` and `nsTextAlignment` go the other way.

## Drawing

### Primitive drawables

`PDFDrawableElement` provides ready-made factories:

```swift
// A horizontal rule
.line(from: .init(x: 0, y: 0), to: .init(x: 200, y: 0), thickness: 1, color: .gray)

// A rounded, filled rectangle
.rect(frame: box, cornerRadius: 6, fillColor: PDFColor(hex: 0x1100F2))

// An ellipse
.ellipse(frame: box, fillColor: .green)
```

### Custom drawing

A custom element returns drawing commands, in its block's coordinates (like its `relativeFrame`); the layout moves them to where the block lands, between a save and a restore of the graphics state:

```swift
var arrow = PDFPath()
arrow.move(to: .init(x: 0, y: 0))
arrow.addLine(to: .init(x: 10, y: 5))
arrow.addLine(to: .init(x: 0, y: 10))
arrow.close()

PDFDrawableElement(relativeFrame: CGRect(x: 0, y: 0, width: 10, height: 10), commands: [
    .fill(arrow, color: .black),
])
```

The commands cover transforms (`.translate`, `.scale`, `.rotate`, `.saveState`, `.restoreState`), clipping (`.clip`), paths (`.fill`, `.stroke`, `.fillAndStroke`), texts (`.text`) and images the engine provides (`.image`). A clip, like a transform, lasts until the element's commands end. Paths take moves, lines, quadratic and cubic curves, rectangles, rounded rectangles, and ellipses, filled with the nonzero winding rule.

A shape from a vector file comes from its SVG path data, then scales to its frame:

```swift
let logo = try PDFPath(svgPathData: "M20.4,0C9.1,0,0,9.1,0,20.4s9.1,20.3,20.4,20.3…Z") // a 40.8 × 40.7 viewBox
let scale = frame.height / 40.7

PDFDrawableElement(relativeFrame: frame, commands: [
    .translate(x: frame.minX, y: frame.minY),
    .scale(x: scale, y: scale),
    .fill(logo, color: .black),
])
```

Every path command is supported, absolute and relative, the elliptical arcs (`A`) included: they become cubic curves.

### SVG documents

`PDFSVGDocument` reads a whole SVG document — a logo, an icon — and draws it scaled to fit a frame, on every platform:

```swift
let logo = try PDFSVGDocument(svg: svgString)
let frame = CGRect(x: 0, y: 0, width: 80, height: 80 / logo.aspectRatio)

PDFDrawableElement(relativeFrame: frame, commands: logo.commands(in: frame))
```

It reads the filled shapes of simple documents, like the ones design tools export: `<path>`, `<rect>`, `<circle>`, `<ellipse>` and `<polygon>`, in groups or not; their fill from the `fill` or `style` attributes or a class of a `<style>` sheet (`#rgb`, `#rrggbb`, `rgb(…)`, `fill-opacity`); their `translate`, `scale` and `rotate` transforms. Strokes, gradients, clipping, masks and texts aren't drawn. It needs no XML parser.

An element can also learn where it lands once paginated — its page, and whether its block opens or closes that page — to adapt to page breaks, like a bar running down several blocks that should stop short at the bottom of a page:

```swift
PDFDrawableElement(relativeFrame: frame) { info in
    let bottom = info.isLastBlockOnPage ? contentBottom : contentBottom + gap
    // info.page, info.pageCount, info.isFirstBlockOnPage are available too.
    return [.stroke(.line(from: top, to: .init(x: top.x, y: bottom)), style: .init(width: 2))]
}
```

### Vector images (iOS)

`PDFVectorImage` draws an SF Symbol, or an image from an asset catalog stored as vectors (an SVG, or a PDF with *Preserve Vector Data* checked), as vector paths. A `UIImage` drawn into a PDF context is embedded as a bitmap; this goes through SwiftUI's `ImageRenderer`, which keeps the image resolution-independent.

```swift
// An SF Symbol, sized like text
let warning = PDFVectorImage(.symbol("exclamationmark.triangle.fill", pointSize: 10, weight: .semibold), color: .black)

// An SVG from an asset catalog, at its own size and in its own colors
let logo = PDFVectorImage(.asset("Logo"))

// The same, at a given size and tinted
let badge = PDFVectorImage(.asset("Logo", bundle: .module, size: CGSize(width: 40, height: 20)), color: .systemBlue)

if let warning {
    elements.append(warning.makeDrawableElement(at: .init(x: 0, y: 0)))
    // `warning.outputSize` is the drawn size, to lay out what follows.
}
```

The initializer returns `nil` when the source names no symbol or asset. The image lands in the layout as an `.image` command, which only the Core Graphics engine draws. `ImageRenderer` only runs on the main thread: rendering a PDF on another thread hops to the main one for each vector image, so don't render on a background thread the main thread is waiting on.

### Bitmap images (iOS)

`PDFBitmapImage` draws a bitmap — a photo, a picture rendered beforehand. The commands only name their images: the bitmap is kept by the engine drawing the document, the one the image is created with. A clip before it gives it a shape:

```swift
func renderBlocks(maxWidth: CGFloat, renderer: PDFRenderer) throws -> [PDFBlock] {
    let frame = CGRect(x: 0, y: 0, width: maxWidth, height: maxWidth * 9 / 16)
    let photo = PDFBitmapImage(image, size: frame.size, engine: renderer.engine)
    let rounded = PDFDrawableElement(relativeFrame: frame, commands: [
        .clip(.roundedRect(frame, cornerRadius: 6)),
    ] + photo.makeDrawableElement(at: frame.origin).commands(.standalone))
    return [PDFBlock(elements: [rounded])]
}
```

The image lands in the layout as an `.image` command, which only the Core Graphics engine draws, in the bitmap's own colors.

## Writing an engine

An engine measures texts and draws laid out documents:

```swift
import PapyrusKitCore

struct CanvasEngine: PDFRenderingEngine {

    func measure(_ text: PDFText, width: CGFloat?) -> PDFTextMetrics {
        // Lay out the text in a box `width` wide (unbounded when nil), lines breaking at
        // word boundaries, with no room around them; return the size the lines take and
        // the bottom right corner of the last glyph.
    }

    func render(_ document: PDFLaidOutDocument) throws -> Data {
        // For each page of `document.pageSize`, play its commands in order:
        // origin at the top left, y going down.
        for page in document.pages {
            for command in page.commands {
                switch command {
                    case .saveState, .restoreState: …
                    case .translate(let x, let y): …
                    case .clip(let path): … // until the state is restored
                    case .fill(let path, let color): …
                    case .text(let text, let frame): … // lay out in `frame.width`, draw from `frame.origin`
                    case .image: break // skip the images you can't provide
                    …
                }
            }
        }
    }
}

let renderer = PDFRenderer(layout: .default, engine: CanvasEngine())
```

A text laid out for drawing must break its lines as it did when measured: the engine measuring a document is the one drawing it. `CoreGraphicsPDFEngine` is the reference: TextKit measures, Core Graphics draws, and `play(_:in:)` plays a single command on a `CGContext`.

## Testing a layout

`PDFFixedPitchTextMeasurer` gives every character the same width: layouts measured with it are predictable anywhere, Linux included. With an engine that draws nothing, a test checks the laid out document:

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

The package's own tests run on macOS and Linux (`swift test`), and on an iOS simulator for the engine:

```sh
swift test                                                                    # macOS
docker run --rm -v "$PWD":/pkg -w /pkg swift:6.2 \
    swift test --scratch-path .build-linux                                    # Linux
xcodebuild test -scheme PapyrusKit-Package -destination 'platform=iOS Simulator,name=iPhone 17 Pro'   # iOS
```

## Units & geometry helpers

PapyrusKit adds convenience helpers for working in print units and Core Graphics geometry:

```swift
CGFloat.inches(1)        // 72 dots (at 72 DPI)
CGFloat.centimeters(2.54) // 72 dots

frame.center             // center point
frame.topRect(height: 60)    // crop from the top
frame.bottomRect(height: 30) // crop from the bottom
point.adding(vector: offset) // translate a point (Apple platforms: CGVector)
```

## Layout notes

- Sections stack vertically — you cannot place two sections side by side.
- Within a section, blocks stack vertically and flow into the next column (then the next page) when they no longer fit.
- A section following a multi-column one starts at the left edge, below its tallest column.
- Use `PDFSection.Position.newPage` to force a section to start on a fresh page.
- A block taller than a page is placed at the top of a page and overflows it: blocks are never split.
- `PDFBlock.prefersNotBeingLastBlock` avoids orphaning a block at the bottom of a column, and `clearsTopMarginWhenIsTopBlock` drops the top margin when a block lands at the top of a column or page.

## Migrating

- From 1.x: 2.0 splits the layout from the drawing. See [MIGRATION.md](MIGRATION.md).
- From 0.4: see [MIGRATION-1.0.md](MIGRATION-1.0.md) first.

## License

PapyrusKit is available under the MIT license. See the [LICENSE](LICENSE) file for
details.
