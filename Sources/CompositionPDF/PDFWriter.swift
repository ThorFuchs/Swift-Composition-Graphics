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
        /// Source Sans 3 and Cascadia Mono from Swift-Fonts, embedded (`UIFontMetrics`).
        case ui
        /// Helvetica and Courier (`StandardFontMetrics`).
        case standard
    }

    /// Which faces the PDF draws.
    public var faces: Faces

    /// A writer for `faces`.
    public init(faces: Faces = .ui) { self.faces = faces }

    /// Why no PDF could be written.
    public enum Failure: Error {
        /// CoreGraphics did not create a PDF context.
        case context
    }

    /// The scene as one PDF page of the scene's size, in points.
    public func pdf(_ scene: Scene) throws -> Data {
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
        draw(scene.items, in: context)
        context.restoreGState()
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

    /// The CoreText font that draws `font`.
    public func ctFont(_ font: FontSpec) -> CTFont {
        switch faces {
        case .standard:
            return CTFontCreateWithName(Self.postScriptName(font) as CFString, font.size, nil)
        case .ui:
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
#endif
