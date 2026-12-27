// SPDX-License-Identifier: Apache-2.0
#if canImport(CoreGraphics) && canImport(CoreText)
import CoreGraphics
import CoreText
import ImageIO
import Foundation
import CompositionLayout
import Fonts

/// Draws a scene into a one-page vector PDF with CoreGraphics and CoreText. Text stays text
/// (searchable and selectable) and is drawn without kerning or ligatures in the faces the layout
/// measured, so the PDF matches the layout exactly: by default Source Sans 3 and Cascadia Mono
/// from Swift-Fonts (`UIFontMetrics`), embedded in the PDF; with `.standard`, Helvetica and
/// Courier (`StandardFontMetrics`).
public struct PDFWriter: Sendable {
    /// Which faces the PDF draws; use the faces the layout measured.
    public enum Faces: Sendable {
        /// Source Sans 3 and Cascadia Mono from Swift-Fonts, embedded (`UIFontMetrics`). A scene that was
        /// measured in Inter is drawn in Inter, which the app links as `FontPackSans` of Swift-Fonts.
        case ui
        /// Helvetica and Courier (`StandardFontMetrics`).
        case standard
    }

    /// Which faces the PDF draws.
    public var faces: Faces

    /// A writer for `faces`.
    public init(faces: Faces = .ui) { self.faces = faces }

    /// Why no PDF could be written.
    public enum Failure: Error, Hashable {
        /// CoreGraphics did not create a PDF context.
        case context
        /// The scene was measured in this family, and the app does not link its font pack.
        case missingFont(String)
    }

    /// The family of proportional text that ``ctFont(_:)`` returns. Drawing a scene uses the family of the scene.
    public var family = UIFontMetrics.Family.sourceSans3

    /// The scene as one PDF page of the scene's size, in points.
    public func pdf(_ scene: Scene) throws -> Data {
        if faces == .ui, scene.sansFamily == .inter, Self.interDescriptors.isEmpty { throw Failure.missingFont(scene.sansFamily.rawValue) }
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: scene.size.width, height: scene.size.height)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &box, nil) else { throw Failure.context }
        context.beginPDFPage(nil)
        draw(scene, in: context)
        context.endPDFPage()
        context.closePDF()
        return data as Data
    }

    /// Draws the scene with its top-left corner at the context's origin, y pointing down.
    public func draw(_ scene: Scene, in context: CGContext) {
        context.saveGState()
        context.translateBy(x: 0, y: scene.size.height)
        context.scaleBy(x: 1, y: -1)
        if let background = scene.background {
            context.setFillColor(cgColor(background))
            context.fill(CGRect(x: 0, y: 0, width: scene.size.width, height: scene.size.height))
        }
        var writer = self
        writer.family = scene.sansFamily
        writer.draw(scene.items, in: context)
        context.restoreGState()
    }

    /// The page of a drawing. ``LocalAssets`` has opened it before, so there is one if the drawing has a PDF.
    static func page(of drawing: SceneDrawing) -> CGPDFPage? {
        drawing.pdf.flatMap { CGDataProvider(data: $0 as CFData) }.flatMap(CGPDFDocument.init)?.page(at: 1)
    }

    func draw(_ items: [SceneItem], in context: CGContext) {
        for item in items {
            switch item {
            case .path(let path, let fill, let stroke):
                let cg = cgPath(path)
                if let fill {
                    context.addPath(cg)
                    context.setFillColor(cgColor(fill))
                    context.fillPath()
                }
                if let stroke {
                    context.addPath(cg)
                    context.setStrokeColor(cgColor(stroke.color))
                    context.setLineWidth(stroke.width)
                    context.setLineCap(stroke.cap == .round ? .round : stroke.cap == .square ? .square : .butt)
                    context.setLineJoin(stroke.roundJoin ? .round : .miter)
                    context.setLineDash(phase: 0, lengths: stroke.dash.map { CGFloat($0) })
                    context.strokePath()
                }
            case .shaded(let path, let top, let bottom):
                let range = path.verticalRange
                guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                      let gradient = CGGradient(colorsSpace: space, colors: [cgColor(top), cgColor(bottom)] as CFArray, locations: [0, 1]) else { continue }
                context.saveGState()
                context.addPath(cgPath(path))
                context.clip()
                context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: range.lowerBound), end: CGPoint(x: 0, y: range.upperBound),
                                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
                context.restoreGState()
            case .filled(let path, let fill):
                context.saveGState()
                context.addPath(cgPath(path))
                context.clip()
                draw(fill, over: path.endPointBox, in: context)
                context.restoreGState()
            case .text(let text):
                drawText(text, in: context)
            case .image(let image, let rect):
                guard let source = CGImageSourceCreateWithData(image.png as CFData, nil), let cg = CGImageSourceCreateImageAtIndex(source, 0, nil) else { continue }
                context.saveGState()
                context.translateBy(x: rect.x, y: rect.maxY)
                context.scaleBy(x: 1, y: -1)
                context.interpolationQuality = .high
                context.draw(cg, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
                context.restoreGState()
            case .drawing(let drawing, let rect):
                guard let page = Self.page(of: drawing) else {
                    if let image = drawing.image { draw([.image(image, in: rect)], in: context) }
                    continue
                }
                // The page as a reader shows it: its visible part, turned as it says. Whole and centered, like the SVG.
                let box = page.getBoxRect(.cropBox), isTurned = page.rotationAngle % 180 != 0
                let shown = isTurned ? CGSize(width: box.height, height: box.width) : box.size
                let scale = min(rect.width / shown.width, rect.height / shown.height)
                context.saveGState()
                context.translateBy(x: rect.midX - shown.width * scale / 2, y: rect.midY + shown.height * scale / 2)
                context.scaleBy(x: scale, y: -scale)
                context.concatenate(page.getDrawingTransform(.cropBox, rect: CGRect(origin: .zero, size: shown), rotate: 0, preserveAspectRatio: true))
                context.clip(to: box)
                context.drawPDFPage(page)
                context.restoreGState()
            case .labeled(let children, let label):
                // A tagged figure, so that a reader can say its alternative text.
                let properties = [CGPDFTagProperty.alternativeText.rawValue: label] as CFDictionary
                CGPDFContextBeginTag(context, .figure, properties)
                draw(children, in: context)
                CGPDFContextEndTag(context)
            case .group(let children, let clip, _):
                context.saveGState()
                if let clip {
                    context.addPath(cgPath(clip))
                    context.clip()
                }
                draw(children, in: context)
                context.restoreGState()
            }
        }
    }

    /// Covers `box` with `fill`. The copies of a tile are drawn as paths and not as a pattern of CoreGraphics, which
    /// would not follow the transform of the context.
    func draw(_ fill: SceneFill, over box: Rect, in context: CGContext) {
        switch fill {
        case .gradient(let angle, let stops):
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let gradient = CGGradient(colorsSpace: space, colors: stops.map { cgColor($0.color) } as CFArray, locations: stops.map { CGFloat($0.offset) }) else { return }
            let (a, b) = SceneFill.ends(angle: angle, in: box)
            context.drawLinearGradient(gradient, start: CGPoint(x: a.x, y: a.y), end: CGPoint(x: b.x, y: b.y),
                                       options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        case .tile(let tile):
            context.setFillColor(cgColor(tile.background))
            context.fill(CGRect(x: box.x - 1, y: box.y - 1, width: box.width + 2, height: box.height + 2))
            let columns = Int((box.x / tile.width).rounded(.down))...Int((box.maxX / tile.width).rounded(.down))
            let rows = Int((box.y / tile.height).rounded(.down))...Int((box.maxY / tile.height).rounded(.down))
            for shape in tile.shapes {
                let path = cgPath(shape.path)
                context.beginPath()
                for row in rows {
                    for column in columns {
                        let origin = CGAffineTransform(translationX: Double(column) * tile.width, y: Double(row) * tile.height)
                        let copies = CGMutablePath()
                        copies.addPath(path, transform: origin)
                        context.addPath(copies)
                    }
                }
                context.setFillColor(cgColor(shape.color))
                context.fillPath(using: .evenOdd)
            }
        }
    }

    func drawText(_ text: SceneText, in context: CGContext) {
        let font = ctFont(text.font)
        let attributes: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTForegroundColorAttributeName: cgColor(text.color),
            kCTKernAttributeName: 0 as CFNumber,
            kCTLigatureAttributeName: 0 as CFNumber,
        ]
        guard let string = CFAttributedStringCreate(nil, text.text as CFString, attributes as CFDictionary) else { return }
        let line = CTLineCreateWithAttributedString(string)
        context.saveGState()
        context.textMatrix = .identity
        context.translateBy(x: text.origin.x, y: text.origin.y)
        context.scaleBy(x: 1, y: -1)
        context.textPosition = .zero
        CTLineDraw(line, context)
        context.restoreGState()
    }

    /// The CoreText font that draws `font`, in ``family`` for proportional text.
    public func ctFont(_ font: FontSpec) -> CTFont {
        switch faces {
        case .standard:
            return CTFontCreateWithName(Self.postScriptName(font) as CFString, font.size, nil)
        case .ui:
            if family == .inter, font.family == .sans, let descriptor = Self.interDescriptors[font.italic] {
                // CoreText ignores axes that are all at their default, as in Regular, and then chooses an optical size by
                // the size of the text. The layout measured 14, so the optical size is fixed as well.
                let axes = [0x7767_6874: font.weight.interWeight(italic: font.italic), 0x6F70_737A: 14] as [Int: Int]
                let instance = CTFontDescriptorCreateCopyWithAttributes(descriptor, [
                    kCTFontVariationAttribute: axes as NSDictionary, kCTFontOpticalSizeAttribute: 14 as NSNumber,
                ] as CFDictionary)
                return CTFontCreateWithFontDescriptor(instance, font.size, nil)
            }
            let name = UIFontMetrics.face(font).postScriptName
            if let descriptor = Self.bundledDescriptors[name] {
                return CTFontCreateWithFontDescriptor(descriptor, font.size, nil)
            }
            return CTFontCreateWithName(name as CFString, font.size, nil)
        }
    }

    /// The faces in Swift-Fonts, by PostScript name, read from the package's files without
    /// registering them with the system.
    nonisolated(unsafe) static let bundledDescriptors: [String: CTFontDescriptor] = {
        var out: [String: CTFontDescriptor] = [:]
        let families = (try? FontLibrary.families()) ?? []
        for family in families where family.id == "source-sans-3" || family.id == "cascadia-mono" {
            for file in family.files {
                let url = FontLibrary.url(of: file) as CFURL
                guard let list = CTFontManagerCreateFontDescriptorsFromURL(url) as? [CTFontDescriptor] else { continue }
                for descriptor in list {
                    if let name = CTFontDescriptorCopyAttribute(descriptor, kCTFontNameAttribute) as? String { out[name] = descriptor }
                }
            }
        }
        return out
    }()

    /// Inter upright and italic, by whether they are italic; empty when the app does not link the Sans pack.
    nonisolated(unsafe) static let interDescriptors: [Bool: CTFontDescriptor] = {
        guard let catalog = try? FontCatalog.bundled(), case .runtime(let family, _) = catalog.lookup(.familyID(FontFamilyID("inter"))) else { return [:] }
        var out: [Bool: CTFontDescriptor] = [:]
        for (italic, id) in [(false, "inter/regular"), (true, "inter/italic")] {
            guard let face = family.face(FontFaceID(id)), let data = try? catalog.verify(face),
                  let descriptor = CTFontManagerCreateFontDescriptorFromData(data as CFData) else { return [:] }
            out[italic] = descriptor
        }
        return out
    }()

    static func postScriptName(_ font: FontSpec) -> String {
        switch (font.family, font.weight.usesBoldFace, font.italic) {
        case (.mono, false, false): "Courier"
        case (.mono, true, false): "Courier-Bold"
        case (.mono, false, true): "Courier-Oblique"
        case (.mono, true, true): "Courier-BoldOblique"
        case (.sans, false, false): "Helvetica"
        case (.sans, true, false): "Helvetica-Bold"
        case (.sans, false, true): "Helvetica-Oblique"
        case (.sans, true, true): "Helvetica-BoldOblique"
        }
    }

    func cgPath(_ path: ScenePath) -> CGPath {
        let p = CGMutablePath()
        for command in path.commands {
            switch command {
            case .move(let a): p.move(to: CGPoint(x: a.x, y: a.y))
            case .line(let a): p.addLine(to: CGPoint(x: a.x, y: a.y))
            case .curve(let a, let b, let c): p.addCurve(to: CGPoint(x: c.x, y: c.y), control1: CGPoint(x: a.x, y: a.y), control2: CGPoint(x: b.x, y: b.y))
            case .close: p.closeSubpath()
            }
        }
        return p
    }

    func cgColor(_ c: RGBA) -> CGColor {
        CGColor(srgbRed: c.red, green: c.green, blue: c.blue, alpha: c.alpha)
    }
}

extension FontWeight {
    /// The weight of the face `UIFontMetrics` measures: medium italic uses the regular italic.
    func interWeight(italic: Bool) -> Int { italic && self == .medium ? 400 : rawValue }
}
#endif
